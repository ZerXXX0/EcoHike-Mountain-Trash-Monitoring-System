/// Detection Service - Coordinates camera capture and TFLite inference
/// 
/// High-level service that combines camera frames with the TFLite model
/// to produce detection results.

import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../models/detection_model.dart';
import '../utils/image_utils.dart';
import 'tflite_service.dart';
import 'camera_service.dart';

/// Detection service state
enum DetectionState {
  uninitialized,
  initializing,
  ready,
  detecting,
  paused,
  error,
}

/// Detection service that combines camera and TFLite for real-time detection
class DetectionService extends ChangeNotifier {
  final TfliteService _tfliteService;
  final CameraService _cameraService;
  
  DetectionState _state = DetectionState.uninitialized;
  String? _errorMessage;
  
  // Current detections
  List<Detection> _currentDetections = [];
  
  // Statistics
  int _totalDetections = 0;
  int _framesProcessed = 0;
  double _avgInferenceTime = 0;
  
  // Detection callback
  void Function(List<Detection>, img.Image)? _onDetection;
  
  // Current frame for capture
  img.Image? _lastFrame;
  List<Detection>? _lastDetections;

  DetectionService({
    required TfliteService tfliteService,
    required CameraService cameraService,
  })  : _tfliteService = tfliteService,
        _cameraService = cameraService;

  /// Current service state
  DetectionState get state => _state;

  /// Is service ready
  bool get isReady => _state == DetectionState.ready || _state == DetectionState.detecting;

  /// Is actively detecting
  bool get isDetecting => _state == DetectionState.detecting;

  /// Current detections
  List<Detection> get currentDetections => _currentDetections;

  /// Error message if any
  String? get errorMessage => _errorMessage;

  /// Last processed frame
  img.Image? get lastFrame => _lastFrame;

  /// Last detections
  List<Detection>? get lastDetections => _lastDetections;

  /// Total detections since start
  int get totalDetections => _totalDetections;

  /// Total frames processed
  int get framesProcessed => _framesProcessed;

  /// Average inference time
  double get avgInferenceTime => _avgInferenceTime;

  /// Initialize detection service
  /// 
  /// Initializes both TFLite and Camera services.
  Future<void> initialize() async {
    if (_state == DetectionState.initializing) return;
    
    _setState(DetectionState.initializing);
    _errorMessage = null;

    try {
      // Initialize TFLite model
      if (!_tfliteService.isInitialized) {
        await _tfliteService.initialize();
      }
      
      // Initialize camera
      if (!_cameraService.isReady) {
        await _cameraService.initialize();
      }
      
      _setState(DetectionState.ready);
      print('DetectionService initialized');
      
    } catch (e) {
      _errorMessage = e.toString();
      _setState(DetectionState.error);
      print('DetectionService initialization failed: $e');
      rethrow;
    }
  }

  /// Start real-time detection
  /// 
  /// [onDetection] - Optional callback for each detection result
  Future<void> startDetection({
    void Function(List<Detection>, img.Image)? onDetection,
  }) async {
    if (!isReady) {
      throw Exception('DetectionService not ready. Call initialize() first.');
    }

    _onDetection = onDetection;
    
    // Start camera stream with frame processing
    await _cameraService.startImageStream(_processFrame);
    
    _setState(DetectionState.detecting);
    print('Detection started');
  }

  /// Process a single camera frame
  void _processFrame(CameraImage cameraImage) {
    // Convert camera image to processable format
    final img.Image? image = ImageUtils.convertCameraImage(cameraImage);
    
    if (image == null) {
      print('Failed to convert camera image');
      _cameraService.frameProcessed();
      return;
    }
    
    // Run async inference
    _runInference(image);
  }

  /// Run TFLite inference on image
  Future<void> _runInference(img.Image image) async {
    try {
      final result = await _tfliteService.runInference(image);
      
      _currentDetections = result.detections;
      _lastFrame = image;
      _lastDetections = result.detections;
      _framesProcessed++;
      _totalDetections += result.detections.length;
      
      // Update running average of inference time
      _avgInferenceTime = _avgInferenceTime == 0
          ? result.totalTimeMs.toDouble()
          : (_avgInferenceTime * 0.9 + result.totalTimeMs * 0.1);
      
      // Call detection callback
      _onDetection?.call(result.detections, image);
      
      notifyListeners();
      
    } catch (e) {
      print('Inference error: $e');
    } finally {
      _cameraService.frameProcessed();
    }
  }

  /// Stop detection
  Future<void> stopDetection() async {
    await _cameraService.stopImageStream();
    _setState(DetectionState.ready);
    print('Detection stopped');
  }

  /// Pause detection (keeps resources)
  Future<void> pauseDetection() async {
    if (_state == DetectionState.detecting) {
      await _cameraService.pause();
      _setState(DetectionState.paused);
    }
  }

  /// Resume detection
  Future<void> resumeDetection() async {
    if (_state == DetectionState.paused) {
      await _cameraService.resume();
      _setState(DetectionState.detecting);
    }
  }

  /// Capture current frame with detections
  /// 
  /// Returns the current frame and its detections for saving.
  Future<CaptureResult?> captureDetection() async {
    if (_lastFrame == null || _lastDetections == null) {
      print('No frame available for capture');
      return null;
    }

    // Take a high-quality picture
    final xFile = await _cameraService.takePicture();
    
    if (xFile == null) {
      // Fall back to last frame
      return CaptureResult(
        image: _lastFrame!,
        detections: List.from(_lastDetections!),
        timestamp: DateTime.now(),
      );
    }

    // Load the captured image
    final img.Image? capturedImage = await ImageUtils.loadImage(xFile.path);
    
    if (capturedImage != null) {
      // Run inference on captured image for accurate detections
      final result = await _tfliteService.runInference(capturedImage);
      
      return CaptureResult(
        image: capturedImage,
        detections: result.detections,
        timestamp: DateTime.now(),
        originalPath: xFile.path,
      );
    }

    return CaptureResult(
      image: _lastFrame!,
      detections: List.from(_lastDetections!),
      timestamp: DateTime.now(),
    );
  }

  /// Get detection statistics
  Map<String, dynamic> getStats() {
    return {
      'framesProcessed': _framesProcessed,
      'totalDetections': _totalDetections,
      'avgInferenceTime': _avgInferenceTime.toStringAsFixed(1),
      'detectionsPerFrame': _framesProcessed > 0
          ? (_totalDetections / _framesProcessed).toStringAsFixed(2)
          : '0',
    };
  }

  /// Reset statistics
  void resetStats() {
    _totalDetections = 0;
    _framesProcessed = 0;
    _avgInferenceTime = 0;
    notifyListeners();
  }

  void _setState(DetectionState newState) {
    _state = newState;
    notifyListeners();
  }

  @override
  void dispose() {
    _tfliteService.dispose();
    _cameraService.dispose();
    super.dispose();
    print('DetectionService disposed');
  }
}

/// Result of a detection capture
class CaptureResult {
  final img.Image image;
  final List<Detection> detections;
  final DateTime timestamp;
  final String? originalPath;

  const CaptureResult({
    required this.image,
    required this.detections,
    required this.timestamp,
    this.originalPath,
  });

  bool get hasDetections => detections.isNotEmpty;

  Detection? get bestDetection =>
      detections.isEmpty ? null : detections.reduce((a, b) => a.confidence > b.confidence ? a : b);
}
