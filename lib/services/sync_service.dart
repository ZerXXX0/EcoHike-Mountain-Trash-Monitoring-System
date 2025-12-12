/// Sync Service - Automatic background synchronization
/// 
/// Manages automatic syncing of detection records to the backend
/// when connectivity is available.

import 'dart:async';
import 'package:flutter/foundation.dart';

import '../models/detection_model.dart';
import '../utils/image_utils.dart';
import 'db_service.dart';
import 'backend_service.dart';
import 'connectivity_service.dart';

/// Sync configuration
class SyncConfig {
  /// Maximum items per sync batch
  static const int batchSize = 10;
  
  /// Delay between batches (to avoid overwhelming server)
  static const Duration batchDelay = Duration(seconds: 2);
  
  /// Minimum delay between sync attempts
  static const Duration minSyncInterval = Duration(minutes: 1);
  
  /// Maximum retries for failed items
  static const int maxRetries = 3;
  
  /// Auto-sync when online
  static const bool autoSyncEnabled = true;
}

/// Sync service state
enum SyncState {
  idle,
  syncing,
  paused,
  error,
}

/// Sync service for background data synchronization
class SyncService extends ChangeNotifier {
  final DbService _dbService;
  final BackendService _backendService;
  final ConnectivityService _connectivityService;
  
  SyncState _state = SyncState.idle;
  String? _lastError;
  DateTime? _lastSyncTime;
  int _pendingCount = 0;
  int _syncedCount = 0;
  int _failedCount = 0;
  bool _autoSyncEnabled = SyncConfig.autoSyncEnabled;
  
  Timer? _syncTimer;
  bool _isSyncing = false;

  SyncService({
    required DbService dbService,
    required BackendService backendService,
    required ConnectivityService connectivityService,
  })  : _dbService = dbService,
        _backendService = backendService,
        _connectivityService = connectivityService;

  /// Current sync state
  SyncState get state => _state;

  /// Last error message
  String? get lastError => _lastError;

  /// Last successful sync time
  DateTime? get lastSyncTime => _lastSyncTime;

  /// Number of pending items
  int get pendingCount => _pendingCount;

  /// Number of synced items in last batch
  int get syncedCount => _syncedCount;

  /// Number of failed items in last batch
  int get failedCount => _failedCount;

  /// Is auto-sync enabled
  bool get autoSyncEnabled => _autoSyncEnabled;

  /// Is currently syncing
  bool get isSyncing => _isSyncing;

  /// Initialize sync service
  Future<void> initialize() async {
    // Update pending count
    await _updatePendingCount();
    
    // Listen for connectivity changes
    _connectivityService.addConnectivityListener(_onConnectivityChanged);
    
    // Start auto-sync if online
    if (_connectivityService.isOnline && _autoSyncEnabled) {
      _startAutoSync();
    }
    
    print('SyncService initialized');
    print('  Pending items: $_pendingCount');
    print('  Auto-sync: $_autoSyncEnabled');
  }

  /// Handle connectivity changes
  void _onConnectivityChanged(ConnectivityStatus status) {
    if (status == ConnectivityStatus.online && _autoSyncEnabled) {
      print('Back online - triggering sync');
      _startAutoSync();
    } else if (status == ConnectivityStatus.offline) {
      print('Went offline - pausing sync');
      _pauseAutoSync();
    }
  }

  /// Start automatic sync timer
  void _startAutoSync() {
    _syncTimer?.cancel();
    
    // Sync immediately
    syncNow();
    
    // Then schedule periodic sync
    _syncTimer = Timer.periodic(
      SyncConfig.minSyncInterval,
      (_) => syncNow(),
    );
  }

  /// Pause automatic sync
  void _pauseAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  /// Enable/disable auto-sync
  void setAutoSync(bool enabled) {
    _autoSyncEnabled = enabled;
    
    if (enabled && _connectivityService.isOnline) {
      _startAutoSync();
    } else {
      _pauseAutoSync();
    }
    
    notifyListeners();
  }

  /// Trigger sync now
  Future<void> syncNow() async {
    if (_isSyncing) {
      print('Sync already in progress');
      return;
    }

    if (!_connectivityService.isOnline) {
      print('Cannot sync - offline');
      _setState(SyncState.error);
      _lastError = 'No network connection';
      return;
    }

    if (!_backendService.hasApiKey) {
      print('Cannot sync - no API key configured');
      _setState(SyncState.error);
      _lastError = 'API key not configured';
      return;
    }

    await _performSync();
  }

  /// Perform the actual sync operation
  Future<void> _performSync() async {
    _isSyncing = true;
    _setState(SyncState.syncing);
    _lastError = null;
    _syncedCount = 0;
    _failedCount = 0;

    try {
      // Get unsynced records in batches
      while (true) {
        final List<DetectionRecord> batch = await _dbService.getUnsyncedDetections(
          limit: SyncConfig.batchSize,
        );
        
        if (batch.isEmpty) {
          print('No more items to sync');
          break;
        }

        // Check connectivity before each batch
        if (!_connectivityService.isOnline) {
          print('Lost connectivity during sync');
          _lastError = 'Connection lost during sync';
          break;
        }

        // Mark items as syncing
        await _dbService.updateSyncStatusBatch(
          batch.map((r) => r.id).toList(),
          SyncStatus.syncing,
        );

        // Sync batch
        final result = await _backendService.syncDetections(
          batch,
          _getImageBase64,
        );

        // Update statuses based on results
        if (result.successIds.isNotEmpty) {
          await _dbService.updateSyncStatusBatch(
            result.successIds,
            SyncStatus.synced,
          );
          _syncedCount += result.successCount;
        }

        if (result.failedIds.isNotEmpty) {
          await _dbService.updateSyncStatusBatch(
            result.failedIds,
            SyncStatus.failed,
          );
          _failedCount += result.failureCount;
        }

        print('Batch synced: ${result.successCount} success, ${result.failureCount} failed');

        // Delay between batches
        if (batch.length == SyncConfig.batchSize) {
          await Future.delayed(SyncConfig.batchDelay);
        }
      }

      _lastSyncTime = DateTime.now();
      _setState(SyncState.idle);
      
    } catch (e) {
      print('Sync error: $e');
      _lastError = e.toString();
      _setState(SyncState.error);
    } finally {
      _isSyncing = false;
      await _updatePendingCount();
      notifyListeners();
    }
  }

  /// Get image as base64 for a record
  Future<String?> _getImageBase64(DetectionRecord record) async {
    return await ImageUtils.imageToBase64(record.imagePath);
  }

  /// Update pending count
  Future<void> _updatePendingCount() async {
    _pendingCount = await _dbService.getUnsyncedCount();
    notifyListeners();
  }

  /// Retry failed items
  Future<void> retryFailed() async {
    // Reset failed items to pending
    final List<DetectionRecord> failed = await _dbService.getFilteredDetections(
      const DetectionFilter(syncStatus: SyncStatus.failed),
    );
    
    if (failed.isEmpty) {
      print('No failed items to retry');
      return;
    }

    await _dbService.updateSyncStatusBatch(
      failed.map((r) => r.id).toList(),
      SyncStatus.pending,
    );
    
    await _updatePendingCount();
    
    // Trigger sync
    syncNow();
  }

  /// Get sync status summary
  Map<String, dynamic> getStatus() {
    return {
      'state': _state.name,
      'pendingCount': _pendingCount,
      'syncedCount': _syncedCount,
      'failedCount': _failedCount,
      'lastSyncTime': _lastSyncTime?.toIso8601String(),
      'lastError': _lastError,
      'autoSyncEnabled': _autoSyncEnabled,
      'isOnline': _connectivityService.isOnline,
    };
  }

  void _setState(SyncState newState) {
    _state = newState;
    notifyListeners();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _connectivityService.removeConnectivityListener(_onConnectivityChanged);
    super.dispose();
    print('SyncService disposed');
  }
}
