/// Bounding Box Painter - Custom painter for drawing detection boxes
/// 
/// Draws bounding boxes with labels and confidence scores
/// overlaid on the camera preview.

import 'package:flutter/material.dart';
import '../models/detection_model.dart';

/// Color palette for different classes
class DetectionColors {
  static const List<Color> classColors = [
    Color(0xFFFF6B6B), // Plastic Bottle - Red
    Color(0xFF4ECDC4), // Plastic Bag - Teal
    Color(0xFFFFE66D), // Paper - Yellow
    Color(0xFFA8D8EA), // Cardboard - Light Blue
    Color(0xFFFF8B94), // Metal Can - Salmon
    Color(0xFF98D8C8), // Glass Bottle - Mint
    Color(0xFFF7DC6F), // Food Wrapper - Gold
    Color(0xFFBB8FCE), // Cigarette - Purple
    Color(0xFF85C1E9), // Other - Sky Blue
  ];

  static Color getColor(int classId) {
    if (classId >= 0 && classId < classColors.length) {
      return classColors[classId];
    }
    return Colors.white;
  }
}

/// Bounding box painter widget
class BoundingBoxPainter extends CustomPainter {
  final List<Detection> detections;
  final Size imageSize;
  final Size previewSize;
  final bool showLabels;
  final bool showConfidence;
  final double strokeWidth;
  final double labelFontSize;
  final bool mirrorHorizontal;

  BoundingBoxPainter({
    required this.detections,
    required this.imageSize,
    required this.previewSize,
    this.showLabels = true,
    this.showConfidence = true,
    this.strokeWidth = 2.0,
    this.labelFontSize = 12.0,
    this.mirrorHorizontal = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty) return;

    for (final detection in detections) {
      _drawDetection(canvas, size, detection);
    }
  }

  void _drawDetection(Canvas canvas, Size size, Detection detection) {
    final Color color = DetectionColors.getColor(detection.classId);
    
    // Calculate scale factors
    final double scaleX = size.width / imageSize.width;
    final double scaleY = size.height / imageSize.height;
    
    // Convert normalized coordinates to pixel coordinates
    double left = detection.bbox.x * imageSize.width * scaleX;
    double top = detection.bbox.y * imageSize.height * scaleY;
    double width = detection.bbox.width * imageSize.width * scaleX;
    double height = detection.bbox.height * imageSize.height * scaleY;
    
    // Mirror horizontally if needed (for front camera)
    if (mirrorHorizontal) {
      left = size.width - left - width;
    }
    
    final Rect rect = Rect.fromLTWH(left, top, width, height);
    
    // Draw bounding box
    final Paint boxPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    
    canvas.drawRect(rect, boxPaint);
    
    // Draw corner accents
    _drawCornerAccents(canvas, rect, color);
    
    // Draw label background and text
    if (showLabels || showConfidence) {
      _drawLabel(canvas, rect, detection, color);
    }
  }

  void _drawCornerAccents(Canvas canvas, Rect rect, Color color) {
    final Paint accentPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 2
      ..strokeCap = StrokeCap.round;
    
    final double cornerLength = 15.0;
    
    // Top-left corner
    canvas.drawLine(
      rect.topLeft,
      Offset(rect.left + cornerLength, rect.top),
      accentPaint,
    );
    canvas.drawLine(
      rect.topLeft,
      Offset(rect.left, rect.top + cornerLength),
      accentPaint,
    );
    
    // Top-right corner
    canvas.drawLine(
      rect.topRight,
      Offset(rect.right - cornerLength, rect.top),
      accentPaint,
    );
    canvas.drawLine(
      rect.topRight,
      Offset(rect.right, rect.top + cornerLength),
      accentPaint,
    );
    
    // Bottom-left corner
    canvas.drawLine(
      rect.bottomLeft,
      Offset(rect.left + cornerLength, rect.bottom),
      accentPaint,
    );
    canvas.drawLine(
      rect.bottomLeft,
      Offset(rect.left, rect.bottom - cornerLength),
      accentPaint,
    );
    
    // Bottom-right corner
    canvas.drawLine(
      rect.bottomRight,
      Offset(rect.right - cornerLength, rect.bottom),
      accentPaint,
    );
    canvas.drawLine(
      rect.bottomRight,
      Offset(rect.right, rect.bottom - cornerLength),
      accentPaint,
    );
  }

  void _drawLabel(Canvas canvas, Rect rect, Detection detection, Color color) {
    // Build label text
    final StringBuffer labelText = StringBuffer();
    
    if (showLabels) {
      labelText.write(detection.className);
    }
    
    if (showConfidence) {
      if (labelText.isNotEmpty) labelText.write(' ');
      labelText.write('${(detection.confidence * 100).toStringAsFixed(0)}%');
    }
    
    final String text = labelText.toString();
    
    // Create text painter
    final TextPainter textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white,
          fontSize: labelFontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    
    // Calculate label position (above the box)
    final double padding = 4.0;
    final double labelWidth = textPainter.width + padding * 2;
    final double labelHeight = textPainter.height + padding * 2;
    
    double labelLeft = rect.left;
    double labelTop = rect.top - labelHeight;
    
    // Keep label on screen
    if (labelTop < 0) {
      labelTop = rect.top;
    }
    if (labelLeft + labelWidth > canvas.getLocalClipBounds().width) {
      labelLeft = canvas.getLocalClipBounds().width - labelWidth;
    }
    
    final Rect labelRect = Rect.fromLTWH(
      labelLeft,
      labelTop,
      labelWidth,
      labelHeight,
    );
    
    // Draw label background
    final Paint labelBgPaint = Paint()..color = color.withOpacity(0.8);
    
    final RRect roundedRect = RRect.fromRectAndRadius(
      labelRect,
      const Radius.circular(4),
    );
    canvas.drawRRect(roundedRect, labelBgPaint);
    
    // Draw label text
    textPainter.paint(
      canvas,
      Offset(labelLeft + padding, labelTop + padding),
    );
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return detections != oldDelegate.detections ||
        imageSize != oldDelegate.imageSize ||
        previewSize != oldDelegate.previewSize;
  }
}

/// Widget to overlay bounding boxes on camera preview
class DetectionOverlay extends StatelessWidget {
  final List<Detection> detections;
  final Size imageSize;
  final bool showLabels;
  final bool showConfidence;
  final bool mirrorHorizontal;

  const DetectionOverlay({
    super.key,
    required this.detections,
    required this.imageSize,
    this.showLabels = true,
    this.showConfidence = true,
    this.mirrorHorizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: BoundingBoxPainter(
            detections: detections,
            imageSize: imageSize,
            previewSize: Size(constraints.maxWidth, constraints.maxHeight),
            showLabels: showLabels,
            showConfidence: showConfidence,
            mirrorHorizontal: mirrorHorizontal,
          ),
        );
      },
    );
  }
}
