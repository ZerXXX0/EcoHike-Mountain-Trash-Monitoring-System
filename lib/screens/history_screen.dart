/// History Screen - View past detections
/// 
/// Lists all saved detections with filtering options,
/// sync status, and navigation to detail view.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'dart:io';

import '../models/detection_model.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../widgets/detection_chip.dart';
import '../widgets/bounding_box_painter.dart';
import 'detection_detail_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<DetectionRecord> _records = [];
  bool _isLoading = true;
  String? _error;
  
  // Filter state
  SyncStatus? _filterSyncStatus;
  int? _filterClassId;
  DateTimeRange? _filterDateRange;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final dbService = Provider.of<DbService>(context, listen: false);
      
      final filter = DetectionFilter(
        syncStatus: _filterSyncStatus,
        classIds: _filterClassId != null ? [_filterClassId!] : null,
        startDate: _filterDateRange?.start,
        endDate: _filterDateRange?.end,
      );
      
      final records = await dbService.getFilteredDetections(filter);
      
      setState(() {
        _records = records;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _FilterSheet(
        currentSyncStatus: _filterSyncStatus,
        currentClassId: _filterClassId,
        currentDateRange: _filterDateRange,
        onApply: (syncStatus, classId, dateRange) {
          setState(() {
            _filterSyncStatus = syncStatus;
            _filterClassId = classId;
            _filterDateRange = dateRange;
          });
          _loadRecords();
        },
      ),
    );
  }

  Future<void> _deleteRecord(DetectionRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Detection'),
        content: const Text('Are you sure you want to delete this detection?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final dbService = Provider.of<DbService>(context, listen: false);
      await dbService.deleteDetection(record.id);
      
      // Delete image files
      try {
        if (record.imagePath.isNotEmpty) {
          await File(record.imagePath).delete();
        }
        if (record.thumbnailPath != null) {
          await File(record.thumbnailPath!).delete();
        }
      } catch (e) {
        debugPrint('Error deleting files: $e');
      }
      
      _loadRecords();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detection History'),
        backgroundColor: const Color(0xFF1A1A2E),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilterSheet,
          ),
          Consumer<SyncService>(
            builder: (context, syncService, _) {
              if (syncService.pendingCount > 0) {
                return IconButton(
                  icon: Stack(
                    children: [
                      const Icon(Icons.sync),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${syncService.pendingCount}',
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                  onPressed: () => syncService.syncNow(),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
            const SizedBox(height: 16),
            Text('Error: $_error'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadRecords,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_records.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No detections yet',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Start scanning to detect trash',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadRecords,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _records.length,
        itemBuilder: (context, index) {
          final record = _records[index];
          return _buildRecordCard(record);
        },
      ),
    );
  }

  Widget _buildRecordCard(DetectionRecord record) {
    final Color classColor = DetectionColors.getColor(record.classId);
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DetectionDetailScreen(record: record),
          ),
        ).then((_) => _loadRecords()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail with overlay
            Stack(
              children: [
                Container(
                  height: 160,
                  width: double.infinity,
                  color: Colors.grey[200],
                  child: record.thumbnailPath != null
                      ? Image.file(
                          File(record.thumbnailPath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image, size: 40),
                          ),
                        )
                      : const Center(
                          child: Icon(Icons.image, size: 40),
                        ),
                ),
                // Class badge
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: classColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      record.className,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                // Sync status
                Positioned(
                  top: 8,
                  right: 8,
                  child: _buildSyncBadge(record.syncStatus),
                ),
                // Confidence
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${(record.confidence * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            // Details
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.access_time,
                              size: 14,
                              color: Colors.grey[600],
                            ),
                            const SizedBox(width: 4),
                            Text(
                              DateFormat('MMM d, y • HH:mm').format(record.timestamp),
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              record.hasLocation
                                  ? Icons.location_on
                                  : Icons.location_off,
                              size: 14,
                              color: record.hasLocation
                                  ? Colors.grey[600]
                                  : Colors.grey[400],
                            ),
                            const SizedBox(width: 4),
                            Text(
                              record.hasLocation
                                  ? '${record.latitude!.toStringAsFixed(4)}, ${record.longitude!.toStringAsFixed(4)}'
                                  : 'No location',
                              style: TextStyle(
                                color: record.hasLocation
                                    ? Colors.grey[600]
                                    : Colors.grey[400],
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _deleteRecord(record),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncBadge(SyncStatus status) {
    final (IconData icon, Color color, String label) = switch (status) {
      SyncStatus.synced => (Icons.cloud_done, Colors.green, 'Synced'),
      SyncStatus.syncing => (Icons.sync, Colors.blue, 'Syncing'),
      SyncStatus.failed => (Icons.cloud_off, Colors.red, 'Failed'),
      SyncStatus.pending => (Icons.cloud_upload, Colors.orange, 'Pending'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Filter Sheet Widget
class _FilterSheet extends StatefulWidget {
  final SyncStatus? currentSyncStatus;
  final int? currentClassId;
  final DateTimeRange? currentDateRange;
  final void Function(SyncStatus?, int?, DateTimeRange?) onApply;

  const _FilterSheet({
    this.currentSyncStatus,
    this.currentClassId,
    this.currentDateRange,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  SyncStatus? _syncStatus;
  int? _classId;
  DateTimeRange? _dateRange;

  @override
  void initState() {
    super.initState();
    _syncStatus = widget.currentSyncStatus;
    _classId = widget.currentClassId;
    _dateRange = widget.currentDateRange;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Filter Detections',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _syncStatus = null;
                      _classId = null;
                      _dateRange = null;
                    });
                  },
                  child: const Text('Clear All'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            
            // Sync Status Filter
            const Text(
              'Sync Status',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _buildFilterChip('All', _syncStatus == null, () {
                  setState(() => _syncStatus = null);
                }),
                _buildFilterChip('Pending', _syncStatus == SyncStatus.pending, () {
                  setState(() => _syncStatus = SyncStatus.pending);
                }),
                _buildFilterChip('Synced', _syncStatus == SyncStatus.synced, () {
                  setState(() => _syncStatus = SyncStatus.synced);
                }),
                _buildFilterChip('Failed', _syncStatus == SyncStatus.failed, () {
                  setState(() => _syncStatus = SyncStatus.failed);
                }),
              ],
            ),
            const SizedBox(height: 16),
            
            // Class Filter
            const Text(
              'Trash Type',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('All Types', _classId == null, () {
                  setState(() => _classId = null);
                }),
                ...TrashClass.labels.asMap().entries.map((entry) {
                  return _buildFilterChip(
                    entry.value,
                    _classId == entry.key,
                    () => setState(() => _classId = entry.key),
                  );
                }),
              ],
            ),
            const SizedBox(height: 16),
            
            // Date Range
            const Text(
              'Date Range',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                  initialDateRange: _dateRange,
                );
                if (range != null) {
                  setState(() => _dateRange = range);
                }
              },
              icon: const Icon(Icons.calendar_today),
              label: Text(
                _dateRange != null
                    ? '${DateFormat('MMM d').format(_dateRange!.start)} - ${DateFormat('MMM d').format(_dateRange!.end)}'
                    : 'Select dates',
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Apply Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  widget.onApply(_syncStatus, _classId, _dateRange);
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Apply Filters'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF4CAF50) : Colors.grey[200],
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.grey[800],
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
