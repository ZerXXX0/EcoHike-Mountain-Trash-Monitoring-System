/// Detection Chip - Compact display widget for detection info
/// 
/// Shows class label, confidence, and optional actions
/// in a compact chip format.

import 'package:flutter/material.dart';
import '../models/detection_model.dart';
import 'bounding_box_painter.dart';

/// Detection chip widget
class DetectionChip extends StatelessWidget {
  final Detection detection;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool compact;

  const DetectionChip({
    super.key,
    required this.detection,
    this.onTap,
    this.onDelete,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = DetectionColors.getColor(detection.classId);
    
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: compact ? 4 : 8,
        ),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 8 : 12,
              height: compact ? 8 : 12,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: compact ? 4 : 8),
            Text(
              detection.className,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: compact ? 12 : 14,
              ),
            ),
            SizedBox(width: compact ? 4 : 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: color.withOpacity(0.3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${(detection.confidence * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: compact ? 10 : 12,
                ),
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onDelete,
                child: Icon(
                  Icons.close,
                  size: compact ? 14 : 18,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// List of detection chips
class DetectionChipList extends StatelessWidget {
  final List<Detection> detections;
  final void Function(Detection)? onTap;
  final bool scrollable;
  final bool compact;

  const DetectionChipList({
    super.key,
    required this.detections,
    this.onTap,
    this.scrollable = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (detections.isEmpty) {
      return const SizedBox.shrink();
    }

    if (scrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: detections.map((d) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: DetectionChip(
                detection: d,
                onTap: onTap != null ? () => onTap!(d) : null,
                compact: compact,
              ),
            );
          }).toList(),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: detections.map((d) {
        return DetectionChip(
          detection: d,
          onTap: onTap != null ? () => onTap!(d) : null,
          compact: compact,
        );
      }).toList(),
    );
  }
}

/// Detection summary card
class DetectionSummaryCard extends StatelessWidget {
  final DetectionRecord record;
  final VoidCallback? onTap;
  final bool showImage;

  const DetectionSummaryCard({
    super.key,
    required this.record,
    this.onTap,
    this.showImage = true,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = DetectionColors.getColor(record.classId);
    
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showImage && record.thumbnailPath != null)
              _buildThumbnail(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          record.className,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      _buildSyncBadge(),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.access_time, size: 14, color: Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        _formatTimestamp(record.timestamp),
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  if (record.hasLocation) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.location_on, size: 14, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text(
                          '${record.latitude!.toStringAsFixed(4)}, ${record.longitude!.toStringAsFixed(4)}',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: record.confidence,
                    backgroundColor: color.withOpacity(0.2),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Confidence: ${(record.confidence * 100).toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnail() {
    return Container(
      height: 120,
      width: double.infinity,
      color: Colors.grey[200],
      child: record.thumbnailPath != null
          ? Image.asset(
              record.thumbnailPath!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Center(
                child: Icon(Icons.image_not_supported, size: 40),
              ),
            )
          : const Center(
              child: Icon(Icons.image, size: 40),
            ),
    );
  }

  Widget _buildSyncBadge() {
    IconData icon;
    Color bgColor;
    Color iconColor;
    
    switch (record.syncStatus) {
      case SyncStatus.synced:
        icon = Icons.cloud_done;
        bgColor = Colors.green.withOpacity(0.1);
        iconColor = Colors.green;
        break;
      case SyncStatus.syncing:
        icon = Icons.sync;
        bgColor = Colors.blue.withOpacity(0.1);
        iconColor = Colors.blue;
        break;
      case SyncStatus.failed:
        icon = Icons.cloud_off;
        bgColor = Colors.red.withOpacity(0.1);
        iconColor = Colors.red;
        break;
      case SyncStatus.pending:
      default:
        icon = Icons.cloud_upload;
        bgColor = Colors.orange.withOpacity(0.1);
        iconColor = Colors.orange;
    }
    
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(icon, size: 16, color: iconColor),
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);
    
    if (diff.inMinutes < 1) {
      return 'Just now';
    } else if (diff.inHours < 1) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inDays < 1) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    }
  }
}
