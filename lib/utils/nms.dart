/// Non-Maximum Suppression (NMS) implementation in Dart
/// 
/// Used to filter overlapping bounding boxes from YOLO detection output.
/// Keeps only the most confident detection when boxes overlap significantly.

import '../models/detection_model.dart';

/// NMS Configuration
class NMSConfig {
  /// IoU threshold - boxes with IoU above this are considered duplicates
  static const double iouThreshold = 0.45;
  
  /// Confidence threshold - detections below this are filtered out
  static const double confidenceThreshold = 0.25;
  
  /// Maximum detections to return
  static const int maxDetections = 100;
}

/// Perform Non-Maximum Suppression on detection list
/// 
/// [detections] - List of raw detections from model output
/// [iouThreshold] - IoU threshold for considering boxes as duplicates (default: 0.45)
/// [confidenceThreshold] - Minimum confidence to keep a detection (default: 0.25)
/// [maxDetections] - Maximum number of detections to return (default: 100)
/// 
/// Returns filtered list of detections
List<Detection> performNMS(
  List<Detection> detections, {
  double iouThreshold = NMSConfig.iouThreshold,
  double confidenceThreshold = NMSConfig.confidenceThreshold,
  int maxDetections = NMSConfig.maxDetections,
}) {
  // Filter by confidence threshold first
  final List<Detection> filtered = detections
      .where((d) => d.confidence >= confidenceThreshold)
      .toList();
  
  if (filtered.isEmpty) {
    return [];
  }
  
  // Sort by confidence (descending)
  filtered.sort((a, b) => b.confidence.compareTo(a.confidence));
  
  final List<Detection> result = [];
  final List<bool> suppressed = List.filled(filtered.length, false);
  
  for (int i = 0; i < filtered.length; i++) {
    if (suppressed[i]) continue;
    
    result.add(filtered[i]);
    
    if (result.length >= maxDetections) break;
    
    // Suppress overlapping boxes with lower confidence
    for (int j = i + 1; j < filtered.length; j++) {
      if (suppressed[j]) continue;
      
      final double iou = filtered[i].bbox.iou(filtered[j].bbox);
      
      if (iou > iouThreshold) {
        // Same class: suppress the lower confidence one
        if (filtered[i].classId == filtered[j].classId) {
          suppressed[j] = true;
        }
        // Different classes with high IoU: use a higher threshold
        else if (iou > 0.7) {
          suppressed[j] = true;
        }
      }
    }
  }
  
  return result;
}

/// Perform class-aware NMS (separate NMS per class)
/// 
/// More accurate but slightly slower. Prevents different classes
/// from suppressing each other.
List<Detection> performClassAwareNMS(
  List<Detection> detections, {
  double iouThreshold = NMSConfig.iouThreshold,
  double confidenceThreshold = NMSConfig.confidenceThreshold,
  int maxDetections = NMSConfig.maxDetections,
}) {
  // Group detections by class
  final Map<int, List<Detection>> byClass = {};
  
  for (final detection in detections) {
    if (detection.confidence < confidenceThreshold) continue;
    
    byClass.putIfAbsent(detection.classId, () => []);
    byClass[detection.classId]!.add(detection);
  }
  
  final List<Detection> result = [];
  
  // Apply NMS per class
  for (final classId in byClass.keys) {
    final List<Detection> classDetections = byClass[classId]!;
    classDetections.sort((a, b) => b.confidence.compareTo(a.confidence));
    
    final List<bool> suppressed = List.filled(classDetections.length, false);
    
    for (int i = 0; i < classDetections.length; i++) {
      if (suppressed[i]) continue;
      
      result.add(classDetections[i]);
      
      for (int j = i + 1; j < classDetections.length; j++) {
        if (suppressed[j]) continue;
        
        final double iou = classDetections[i].bbox.iou(classDetections[j].bbox);
        
        if (iou > iouThreshold) {
          suppressed[j] = true;
        }
      }
    }
  }
  
  // Sort all results by confidence and limit
  result.sort((a, b) => b.confidence.compareTo(a.confidence));
  
  return result.take(maxDetections).toList();
}

/// Soft-NMS implementation
/// 
/// Instead of completely suppressing overlapping boxes,
/// reduce their confidence scores proportionally to IoU.
/// This can help detect closely packed objects.
List<Detection> performSoftNMS(
  List<Detection> detections, {
  double iouThreshold = NMSConfig.iouThreshold,
  double confidenceThreshold = NMSConfig.confidenceThreshold,
  int maxDetections = NMSConfig.maxDetections,
  double sigma = 0.5,
}) {
  // Filter and copy detections (we'll modify confidence)
  final List<_MutableDetection> mutableDetections = detections
      .where((d) => d.confidence >= confidenceThreshold)
      .map((d) => _MutableDetection(
            bbox: d.bbox,
            classId: d.classId,
            confidence: d.confidence,
          ))
      .toList();
  
  if (mutableDetections.isEmpty) {
    return [];
  }
  
  final List<Detection> result = [];
  
  while (mutableDetections.isNotEmpty && result.length < maxDetections) {
    // Find detection with highest confidence
    int maxIdx = 0;
    double maxConf = mutableDetections[0].confidence;
    
    for (int i = 1; i < mutableDetections.length; i++) {
      if (mutableDetections[i].confidence > maxConf) {
        maxConf = mutableDetections[i].confidence;
        maxIdx = i;
      }
    }
    
    if (maxConf < confidenceThreshold) break;
    
    final _MutableDetection best = mutableDetections.removeAt(maxIdx);
    result.add(Detection(
      bbox: best.bbox,
      classId: best.classId,
      confidence: best.confidence,
    ));
    
    // Apply Gaussian penalty to overlapping boxes
    for (final detection in mutableDetections) {
      final double iou = best.bbox.iou(detection.bbox);
      
      if (iou > 0) {
        // Gaussian weighting
        final double weight = exp(-iou * iou / sigma);
        detection.confidence *= weight;
      }
    }
    
    // Remove detections that fell below threshold
    mutableDetections.removeWhere((d) => d.confidence < confidenceThreshold);
  }
  
  return result;
}

/// Helper class for mutable confidence in Soft-NMS
class _MutableDetection {
  final BoundingBox bbox;
  final int classId;
  double confidence;
  
  _MutableDetection({
    required this.bbox,
    required this.classId,
    required this.confidence,
  });
}

/// Math helper: exponential function
double exp(double x) {
  // Using Taylor series approximation for better performance
  // on mobile devices when not using dart:math
  if (x.abs() < 0.001) return 1.0 + x;
  
  double result = 1.0;
  double term = 1.0;
  
  for (int i = 1; i <= 10; i++) {
    term *= x / i;
    result += term;
  }
  
  return result;
}

/// Batch NMS for processing multiple images
List<List<Detection>> batchNMS(
  List<List<Detection>> batchDetections, {
  double iouThreshold = NMSConfig.iouThreshold,
  double confidenceThreshold = NMSConfig.confidenceThreshold,
  int maxDetections = NMSConfig.maxDetections,
}) {
  return batchDetections
      .map((detections) => performNMS(
            detections,
            iouThreshold: iouThreshold,
            confidenceThreshold: confidenceThreshold,
            maxDetections: maxDetections,
          ))
      .toList();
}
