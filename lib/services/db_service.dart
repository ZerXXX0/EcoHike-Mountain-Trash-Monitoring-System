/// Database Service - SQLite storage for detection records
/// 
/// Provides persistent storage for detection records including:
/// - CRUD operations for detections
/// - Filtering and querying
/// - Sync status management

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../models/detection_model.dart';

/// Database configuration
class DbConfig {
  static const String databaseName = 'mountain_trash_monitor.db';
  static const int databaseVersion = 1;
  static const String detectionsTable = 'detections';
}

/// Database service for SQLite operations
class DbService extends ChangeNotifier {
  static DbService? _instance;
  Database? _database;
  bool _isInitialized = false;

  /// Singleton accessor
  static DbService get instance {
    _instance ??= DbService._();
    return _instance!;
  }

  DbService._();

  /// Factory constructor returning singleton
  factory DbService() => instance;

  /// Check if database is initialized
  bool get isInitialized => _isInitialized;

  /// Initialize database
  Future<void> initialize() async {
    if (_isInitialized) return;

    final String dbPath = await _getDatabasePath();
    
    _database = await openDatabase(
      dbPath,
      version: DbConfig.databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );

    _isInitialized = true;
    print('Database initialized at: $dbPath');
  }

  /// Get database path
  Future<String> _getDatabasePath() async {
    final directory = await getApplicationDocumentsDirectory();
    return path.join(directory.path, DbConfig.databaseName);
  }

  /// Create database tables
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE ${DbConfig.detectionsTable} (
        id TEXT PRIMARY KEY,
        timestamp TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        confidence REAL NOT NULL,
        class_id INTEGER NOT NULL,
        image_path TEXT NOT NULL,
        thumbnail_path TEXT,
        sync_status INTEGER NOT NULL DEFAULT 0,
        device_id TEXT,
        created_at TEXT NOT NULL,
        bbox_x REAL NOT NULL,
        bbox_y REAL NOT NULL,
        bbox_width REAL NOT NULL,
        bbox_height REAL NOT NULL
      )
    ''');

    // Create indices for common queries
    await db.execute('''
      CREATE INDEX idx_timestamp ON ${DbConfig.detectionsTable} (timestamp)
    ''');
    
    await db.execute('''
      CREATE INDEX idx_sync_status ON ${DbConfig.detectionsTable} (sync_status)
    ''');
    
    await db.execute('''
      CREATE INDEX idx_class_id ON ${DbConfig.detectionsTable} (class_id)
    ''');

    print('Database tables created');
  }

  /// Handle database upgrades
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Handle future schema migrations here
    print('Database upgraded from $oldVersion to $newVersion');
  }

  /// Ensure database is ready
  Future<Database> get database async {
    if (!_isInitialized) {
      await initialize();
    }
    return _database!;
  }

  /// Insert a new detection record
  Future<void> insertDetection(DetectionRecord record) async {
    final db = await database;
    
    await db.insert(
      DbConfig.detectionsTable,
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    
    notifyListeners();
    print('Detection inserted: ${record.id}');
  }

  /// Insert multiple detection records
  Future<void> insertDetections(List<DetectionRecord> records) async {
    final db = await database;
    
    final batch = db.batch();
    for (final record in records) {
      batch.insert(
        DbConfig.detectionsTable,
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
    
    notifyListeners();
    print('Inserted ${records.length} detections');
  }

  /// Get all detection records
  Future<List<DetectionRecord>> getAllDetections({
    int? limit,
    int? offset,
    String orderBy = 'timestamp DESC',
  }) async {
    final db = await database;
    
    final List<Map<String, dynamic>> maps = await db.query(
      DbConfig.detectionsTable,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    
    return maps.map((map) => DetectionRecord.fromMap(map)).toList();
  }

  /// Get detection by ID
  Future<DetectionRecord?> getDetectionById(String id) async {
    final db = await database;
    
    final List<Map<String, dynamic>> maps = await db.query(
      DbConfig.detectionsTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    
    if (maps.isEmpty) return null;
    return DetectionRecord.fromMap(maps.first);
  }

  /// Get detections with filter
  Future<List<DetectionRecord>> getFilteredDetections(
    DetectionFilter filter, {
    int? limit,
    int? offset,
    String orderBy = 'timestamp DESC',
  }) async {
    final db = await database;
    
    final List<String> whereClauses = [];
    final List<dynamic> whereArgs = [];
    
    if (filter.startDate != null) {
      whereClauses.add('timestamp >= ?');
      whereArgs.add(filter.startDate!.toIso8601String());
    }
    
    if (filter.endDate != null) {
      whereClauses.add('timestamp <= ?');
      whereArgs.add(filter.endDate!.toIso8601String());
    }
    
    if (filter.classIds != null && filter.classIds!.isNotEmpty) {
      final placeholders = filter.classIds!.map((_) => '?').join(',');
      whereClauses.add('class_id IN ($placeholders)');
      whereArgs.addAll(filter.classIds!);
    }
    
    if (filter.syncStatus != null) {
      whereClauses.add('sync_status = ?');
      whereArgs.add(filter.syncStatus!.index);
    }
    
    if (filter.minConfidence != null) {
      whereClauses.add('confidence >= ?');
      whereArgs.add(filter.minConfidence);
    }
    
    if (filter.hasLocation != null) {
      if (filter.hasLocation!) {
        whereClauses.add('latitude IS NOT NULL AND longitude IS NOT NULL');
      } else {
        whereClauses.add('latitude IS NULL OR longitude IS NULL');
      }
    }
    
    final String? where = whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null;
    
    final List<Map<String, dynamic>> maps = await db.query(
      DbConfig.detectionsTable,
      where: where,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    
    return maps.map((map) => DetectionRecord.fromMap(map)).toList();
  }

  /// Get unsynced detections
  Future<List<DetectionRecord>> getUnsyncedDetections({int? limit}) async {
    return getFilteredDetections(
      const DetectionFilter(syncStatus: SyncStatus.pending),
      limit: limit,
    );
  }

  /// Update detection sync status
  Future<void> updateSyncStatus(String id, SyncStatus status) async {
    final db = await database;
    
    await db.update(
      DbConfig.detectionsTable,
      {'sync_status': status.index},
      where: 'id = ?',
      whereArgs: [id],
    );
    
    notifyListeners();
  }

  /// Batch update sync status
  Future<void> updateSyncStatusBatch(List<String> ids, SyncStatus status) async {
    final db = await database;
    
    final batch = db.batch();
    for (final id in ids) {
      batch.update(
        DbConfig.detectionsTable,
        {'sync_status': status.index},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    await batch.commit(noResult: true);
    
    notifyListeners();
  }

  /// Delete detection
  Future<void> deleteDetection(String id) async {
    final db = await database;
    
    await db.delete(
      DbConfig.detectionsTable,
      where: 'id = ?',
      whereArgs: [id],
    );
    
    notifyListeners();
    print('Detection deleted: $id');
  }

  /// Delete multiple detections
  Future<void> deleteDetections(List<String> ids) async {
    final db = await database;
    
    final placeholders = ids.map((_) => '?').join(',');
    await db.delete(
      DbConfig.detectionsTable,
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
    
    notifyListeners();
    print('Deleted ${ids.length} detections');
  }

  /// Delete synced detections older than specified days
  Future<int> deleteOldSyncedDetections(int daysOld) async {
    final db = await database;
    
    final cutoffDate = DateTime.now().subtract(Duration(days: daysOld));
    
    final int count = await db.delete(
      DbConfig.detectionsTable,
      where: 'sync_status = ? AND timestamp < ?',
      whereArgs: [SyncStatus.synced.index, cutoffDate.toIso8601String()],
    );
    
    notifyListeners();
    print('Deleted $count old synced detections');
    return count;
  }

  /// Get detection count
  Future<int> getDetectionCount({DetectionFilter? filter}) async {
    final db = await database;
    
    if (filter == null || !filter.hasFilters) {
      final result = await db.rawQuery(
        'SELECT COUNT(*) as count FROM ${DbConfig.detectionsTable}',
      );
      return Sqflite.firstIntValue(result) ?? 0;
    }
    
    // Build count query with filter
    final List<String> whereClauses = [];
    final List<dynamic> whereArgs = [];
    
    if (filter.syncStatus != null) {
      whereClauses.add('sync_status = ?');
      whereArgs.add(filter.syncStatus!.index);
    }
    
    if (filter.startDate != null) {
      whereClauses.add('timestamp >= ?');
      whereArgs.add(filter.startDate!.toIso8601String());
    }
    
    final String where = whereClauses.join(' AND ');
    
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM ${DbConfig.detectionsTable} WHERE $where',
      whereArgs,
    );
    
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Get count of unsynced detections
  Future<int> getUnsyncedCount() async {
    return getDetectionCount(
      filter: const DetectionFilter(syncStatus: SyncStatus.pending),
    );
  }

  /// Get detections grouped by class
  Future<Map<int, int>> getDetectionCountByClass() async {
    final db = await database;
    
    final result = await db.rawQuery('''
      SELECT class_id, COUNT(*) as count 
      FROM ${DbConfig.detectionsTable} 
      GROUP BY class_id
    ''');
    
    return Map.fromEntries(
      result.map((row) => MapEntry(
        row['class_id'] as int,
        row['count'] as int,
      )),
    );
  }

  /// Get detections by date range
  Future<Map<String, int>> getDetectionCountByDate({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final db = await database;
    
    final start = startDate ?? DateTime.now().subtract(const Duration(days: 30));
    final end = endDate ?? DateTime.now();
    
    final result = await db.rawQuery('''
      SELECT DATE(timestamp) as date, COUNT(*) as count 
      FROM ${DbConfig.detectionsTable} 
      WHERE timestamp >= ? AND timestamp <= ?
      GROUP BY DATE(timestamp)
      ORDER BY date
    ''', [start.toIso8601String(), end.toIso8601String()]);
    
    return Map.fromEntries(
      result.map((row) => MapEntry(
        row['date'] as String,
        row['count'] as int,
      )),
    );
  }

  /// Get database size in bytes
  Future<int> getDatabaseSize() async {
    final dbPath = await _getDatabasePath();
    final file = await compute(_getFileSize, dbPath);
    return file;
  }

  static Future<int> _getFileSize(String path) async {
    final file = File(path);
    if (await file.exists()) {
      return await file.length();
    }
    return 0;
  }

  /// Close database
  Future<void> close() async {
    await _database?.close();
    _database = null;
    _isInitialized = false;
    print('Database closed');
  }

  /// Clear all data (for testing/reset)
  Future<void> clearAllData() async {
    final db = await database;
    await db.delete(DbConfig.detectionsTable);
    notifyListeners();
    print('All data cleared');
  }
}

// File import for database size calculation
import 'dart:io';
