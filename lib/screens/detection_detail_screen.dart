/// Detection Detail Screen - View single detection details
/// 
/// Shows full-size image, map location, metadata, and actions
/// for a specific detection record.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../models/detection_model.dart';
import '../services/db_service.dart';
import '../widgets/bounding_box_painter.dart';

class DetectionDetailScreen extends StatefulWidget {
  final DetectionRecord record;

  const DetectionDetailScreen({
    super.key,
    required this.record,
  });

  @override
  State<DetectionDetailScreen> createState() => _DetectionDetailScreenState();
}

class _DetectionDetailScreenState extends State<DetectionDetailScreen> {
  late DetectionRecord _record;
  bool _showBoundingBox = true;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
  }

  Future<void> _deleteRecord() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Detection'),
        content: const Text(
          'Are you sure you want to delete this detection? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final dbService = Provider.of<DbService>(context, listen: false);
      await dbService.deleteDetection(_record.id);
      
      // Delete files
      try {
        if (_record.imagePath.isNotEmpty) {
          await File(_record.imagePath).delete();
        }
        if (_record.thumbnailPath != null) {
          await File(_record.thumbnailPath!).delete();
        }
      } catch (e) {
        debugPrint('Error deleting files: $e');
      }
      
      if (mounted) {
        Navigator.pop(context);
      }
    }
  }

  void _openInMaps() {
    if (!_record.hasLocation) return;
    
    // TODO: Implement map opening with url_launcher
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Location: ${_record.latitude!.toStringAsFixed(6)}, ${_record.longitude!.toStringAsFixed(6)}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color classColor = DetectionColors.getColor(_record.classId);
    
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_record.className),
        actions: [
          IconButton(
            icon: Icon(
              _showBoundingBox ? Icons.visibility : Icons.visibility_off,
            ),
            onPressed: () {
              setState(() => _showBoundingBox = !_showBoundingBox);
            },
            tooltip: 'Toggle bounding box',
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _deleteRecord,
          ),
        ],
      ),
      body: Column(
        children: [
          // Image Section
          Expanded(
            flex: 3,
            child: _buildImageSection(classColor),
          ),
          
          // Details Section
          Expanded(
            flex: 2,
            child: _buildDetailsSection(classColor),
          ),
        ],
      ),
    );
  }

  Widget _buildImageSection(Color classColor) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Full Image
        InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: _record.imagePath.isNotEmpty
              ? Image.file(
                  File(_record.imagePath),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.broken_image,
                          size: 64,
                          color: Colors.white54,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Image not found',
                          style: TextStyle(color: Colors.white54),
                        ),
                      ],
                    ),
                  ),
                )
              : const Center(
                  child: Icon(Icons.image, size: 64, color: Colors.white54),
                ),
        ),
        
        // Bounding Box Overlay
        if (_showBoundingBox)
          Positioned.fill(
            child: CustomPaint(
              painter: _SingleBoxPainter(
                bbox: _record.bbox,
                color: classColor,
              ),
            ),
          ),
        
        // Class Badge
        Positioned(
          top: 16,
          left: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: classColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: classColor.withOpacity(0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.label, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Text(
                  _record.className,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
        
        // Confidence Badge
        Positioned(
          top: 16,
          right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${(_record.confidence * 100).toStringAsFixed(1)}%',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsSection(Color classColor) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey[700],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            
            // Sync Status
            _buildSyncStatusCard(),
            const SizedBox(height: 16),
            
            // Info Cards
            Row(
              children: [
                Expanded(
                  child: _buildInfoCard(
                    icon: Icons.access_time,
                    label: 'Time',
                    value: DateFormat('MMM d, y\nHH:mm:ss').format(_record.timestamp),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildInfoCard(
                    icon: Icons.straighten,
                    label: 'Confidence',
                    value: '${(_record.confidence * 100).toStringAsFixed(1)}%',
                    valueColor: classColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            
            // Location Card
            _buildLocationCard(classColor),
            const SizedBox(height: 12),
            
            // Bounding Box Info
            _buildBboxCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncStatusCard() {
    final (IconData icon, Color color, String label, String desc) = switch (_record.syncStatus) {
      SyncStatus.synced => (
          Icons.cloud_done,
          Colors.green,
          'Synced',
          'This detection has been uploaded to the server'
        ),
      SyncStatus.syncing => (
          Icons.sync,
          Colors.blue,
          'Syncing',
          'Upload in progress...'
        ),
      SyncStatus.failed => (
          Icons.cloud_off,
          Colors.red,
          'Sync Failed',
          'Failed to upload. Will retry when online.'
        ),
      SyncStatus.pending => (
          Icons.cloud_upload,
          Colors.orange,
          'Pending Sync',
          'Will be uploaded when connected'
        ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  desc,
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.grey[500], size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: Colors.grey[500],
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard(Color classColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _record.hasLocation ? Icons.location_on : Icons.location_off,
                color: _record.hasLocation ? classColor : Colors.grey[500],
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                'Location',
                style: TextStyle(
                  color: Colors.grey[500],
                  fontSize: 12,
                ),
              ),
              const Spacer(),
              if (_record.hasLocation)
                TextButton.icon(
                  onPressed: _openInMaps,
                  icon: const Icon(Icons.map, size: 16),
                  label: const Text('Open'),
                  style: TextButton.styleFrom(
                    foregroundColor: classColor,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(60, 30),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_record.hasLocation)
            Text(
              '${_record.latitude!.toStringAsFixed(6)}, ${_record.longitude!.toStringAsFixed(6)}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            )
          else
            Text(
              'Location not available',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBboxCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.crop_square, color: Colors.grey[500], size: 16),
              const SizedBox(width: 6),
              Text(
                'Bounding Box',
                style: TextStyle(
                  color: Colors.grey[500],
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'X: ${(_record.bbox.x * 100).toStringAsFixed(1)}%  '
            'Y: ${(_record.bbox.y * 100).toStringAsFixed(1)}%\n'
            'W: ${(_record.bbox.width * 100).toStringAsFixed(1)}%  '
            'H: ${(_record.bbox.height * 100).toStringAsFixed(1)}%',
            style: TextStyle(
              color: Colors.grey[400],
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

/// Simple painter for single bounding box
class _SingleBoxPainter extends CustomPainter {
  final BoundingBox bbox;
  final Color color;

  _SingleBoxPainter({
    required this.bbox,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    final Rect rect = Rect.fromLTWH(
      bbox.x * size.width,
      bbox.y * size.height,
      bbox.width * size.width,
      bbox.height * size.height,
    );

    canvas.drawRect(rect, paint);

    // Corner accents
    final double cornerLength = 20.0;
    final Paint accentPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    // Draw corners
    _drawCorner(canvas, rect.topLeft, 1, 1, cornerLength, accentPaint);
    _drawCorner(canvas, rect.topRight, -1, 1, cornerLength, accentPaint);
    _drawCorner(canvas, rect.bottomLeft, 1, -1, cornerLength, accentPaint);
    _drawCorner(canvas, rect.bottomRight, -1, -1, cornerLength, accentPaint);
  }

  void _drawCorner(
    Canvas canvas,
    Offset corner,
    int xDir,
    int yDir,
    double length,
    Paint paint,
  ) {
    canvas.drawLine(
      corner,
      Offset(corner.dx + xDir * length, corner.dy),
      paint,
    );
    canvas.drawLine(
      corner,
      Offset(corner.dx, corner.dy + yDir * length),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SingleBoxPainter oldDelegate) {
    return bbox != oldDelegate.bbox || color != oldDelegate.color;
  }
}
