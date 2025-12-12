/// Connectivity Service - Network state monitoring
/// 
/// Monitors network connectivity and notifies the app when
/// online/offline status changes for sync operations.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Connectivity status
enum ConnectivityStatus {
  online,
  offline,
  unknown,
}

/// Connectivity service for network monitoring
class ConnectivityService extends ChangeNotifier {
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  
  ConnectivityStatus _status = ConnectivityStatus.unknown;
  List<ConnectivityResult> _currentResults = [];
  bool _isInitialized = false;

  // Callbacks for connectivity changes
  final List<void Function(ConnectivityStatus)> _listeners = [];

  /// Current connectivity status
  ConnectivityStatus get status => _status;

  /// Is device online
  bool get isOnline => _status == ConnectivityStatus.online;

  /// Is device offline
  bool get isOffline => _status == ConnectivityStatus.offline;

  /// Is service initialized
  bool get isInitialized => _isInitialized;

  /// Current connection types
  List<ConnectivityResult> get connectionTypes => _currentResults;

  /// Check if on WiFi
  bool get isWifi => _currentResults.contains(ConnectivityResult.wifi);

  /// Check if on mobile data
  bool get isMobile => _currentResults.contains(ConnectivityResult.mobile);

  /// Initialize connectivity monitoring
  Future<void> initialize() async {
    if (_isInitialized) return;

    // Get initial status
    await checkConnectivity();

    // Listen for changes
    _subscription = _connectivity.onConnectivityChanged.listen(
      _handleConnectivityChange,
    );

    _isInitialized = true;
    print('ConnectivityService initialized: $_status');
  }

  /// Handle connectivity changes
  void _handleConnectivityChange(List<ConnectivityResult> results) {
    _currentResults = results;
    final ConnectivityStatus newStatus = _mapResults(results);
    
    if (newStatus != _status) {
      final ConnectivityStatus oldStatus = _status;
      _status = newStatus;
      
      print('Connectivity changed: $oldStatus -> $newStatus');
      
      // Notify listeners
      notifyListeners();
      
      // Call registered callbacks
      for (final callback in _listeners) {
        callback(newStatus);
      }
    }
  }

  /// Map connectivity results to status
  ConnectivityStatus _mapResults(List<ConnectivityResult> results) {
    if (results.isEmpty || results.contains(ConnectivityResult.none)) {
      return ConnectivityStatus.offline;
    }
    
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.mobile) ||
        results.contains(ConnectivityResult.ethernet)) {
      return ConnectivityStatus.online;
    }
    
    return ConnectivityStatus.unknown;
  }

  /// Check current connectivity
  Future<ConnectivityStatus> checkConnectivity() async {
    try {
      final List<ConnectivityResult> results =
          await _connectivity.checkConnectivity();
      _currentResults = results;
      _status = _mapResults(results);
      notifyListeners();
      return _status;
    } catch (e) {
      print('Error checking connectivity: $e');
      return _status;
    }
  }

  /// Register callback for connectivity changes
  void addConnectivityListener(void Function(ConnectivityStatus) callback) {
    _listeners.add(callback);
  }

  /// Remove callback
  void removeConnectivityListener(void Function(ConnectivityStatus) callback) {
    _listeners.remove(callback);
  }

  /// Wait for online status
  /// 
  /// Returns immediately if already online, otherwise waits
  /// for connectivity change.
  Future<void> waitForOnline({Duration? timeout}) async {
    if (isOnline) return;

    final completer = Completer<void>();
    
    void listener(ConnectivityStatus status) {
      if (status == ConnectivityStatus.online && !completer.isCompleted) {
        completer.complete();
      }
    }

    addConnectivityListener(listener);

    try {
      if (timeout != null) {
        await completer.future.timeout(timeout, onTimeout: () {
          throw TimeoutException('Waiting for online timed out');
        });
      } else {
        await completer.future;
      }
    } finally {
      removeConnectivityListener(listener);
    }
  }

  /// Get connection type description
  String get connectionDescription {
    if (_currentResults.isEmpty || isOffline) {
      return 'Offline';
    }
    
    final types = _currentResults
        .where((r) => r != ConnectivityResult.none)
        .map(_resultName)
        .toList();
    
    return types.isEmpty ? 'Unknown' : types.join(', ');
  }

  String _resultName(ConnectivityResult result) {
    switch (result) {
      case ConnectivityResult.wifi:
        return 'WiFi';
      case ConnectivityResult.mobile:
        return 'Mobile';
      case ConnectivityResult.ethernet:
        return 'Ethernet';
      case ConnectivityResult.vpn:
        return 'VPN';
      case ConnectivityResult.bluetooth:
        return 'Bluetooth';
      case ConnectivityResult.other:
        return 'Other';
      case ConnectivityResult.none:
        return 'None';
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _listeners.clear();
    super.dispose();
    print('ConnectivityService disposed');
  }
}
