/// Camera Service - Manages camera initialization and frame capture
/// 
/// Provides a camera stream for real-time object detection,
/// handles camera lifecycle and permissions.

import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// Camera configuration
class CameraConfig {
  /// Target resolution for detection
  static const ResolutionPreset resolution = ResolutionPreset.medium;
  
  /// Target FPS for frame processing (not camera FPS)
  static const int targetProcessingFps = 10;
  
  /// Enable audio recording
  static const bool enableAudio = false;
  
  /// Image format for processing
  static const ImageFormatGroup imageFormat = ImageFormatGroup.yuv420;
}

/// Camera state
enum CameraState {
  uninitialized,
  initializing,
  ready,
  streaming,
  paused,
  error,
}

/// Camera service for managing camera operations
class CameraService extends ChangeNotifier {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  CameraDescription? _currentCamera;
  CameraState _state = CameraState.uninitialized;
  String? _errorMessage;
  
  // Frame callback for processing
  void Function(CameraImage)? _onFrame;
  
  // Frame rate limiting
  DateTime _lastFrameTime = DateTime.now();
  final int _minFrameIntervalMs = 1000 ~/ CameraConfig.targetProcessingFps;
  bool _isProcessingFrame = false;

  /// Current camera controller
  CameraController? get controller => _controller;

  /// Current camera state
  CameraState get state => _state;

  /// Is camera ready for use
  bool get isReady => _state == CameraState.ready || _state == CameraState.streaming;

  /// Is camera currently streaming
  bool get isStreaming => _state == CameraState.streaming;

  /// Error message if any
  String? get errorMessage => _errorMessage;

  /// Available cameras
  List<CameraDescription> get cameras => _cameras;

  /// Current camera
  CameraDescription? get currentCamera => _currentCamera;

  /// Check if front camera is active
  bool get isFrontCamera =>
      _currentCamera?.lensDirection == CameraLensDirection.front;

  /// Initialize camera service
  /// 
  /// Discovers available cameras and initializes the default (back) camera.
  Future<void> initialize() async {
    if (_state == CameraState.initializing) return;
    
    _setState(CameraState.initializing);
    _errorMessage = null;

    try {
      // Get available cameras
      _cameras = await availableCameras();
      
      if (_cameras.isEmpty) {
        throw Exception('No cameras available');
      }
      
      // Select back camera by default
      _currentCamera = _cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras.first,
      );
      
      // Initialize controller
      await _initializeController();
      
      _setState(CameraState.ready);
      print('Camera initialized: ${_currentCamera!.name}');
      
    } catch (e) {
      _errorMessage = e.toString();
      _setState(CameraState.error);
      print('Camera initialization failed: $e');
      rethrow;
    }
  }

  /// Initialize camera controller with current camera
  Future<void> _initializeController() async {
    if (_currentCamera == null) {
      throw Exception('No camera selected');
    }

    // Dispose existing controller
    await _controller?.dispose();

    _controller = CameraController(
      _currentCamera!,
      CameraConfig.resolution,
      enableAudio: CameraConfig.enableAudio,
      imageFormatGroup: CameraConfig.imageFormat,
    );

    await _controller!.initialize();
    
    // Lock focus for consistent detection
    try {
      await _controller!.setFocusMode(FocusMode.auto);
    } catch (e) {
      print('Could not set focus mode: $e');
    }

    // Set exposure mode
    try {
      await _controller!.setExposureMode(ExposureMode.auto);
    } catch (e) {
      print('Could not set exposure mode: $e');
    }
  }

  /// Switch between front and back cameras
  Future<void> switchCamera() async {
    if (_cameras.length < 2) {
      print('Only one camera available');
      return;
    }

    final bool wasStreaming = isStreaming;
    
    if (wasStreaming) {
      await stopImageStream();
    }

    // Find next camera
    final int currentIndex = _cameras.indexOf(_currentCamera!);
    _currentCamera = _cameras[(currentIndex + 1) % _cameras.length];

    await _initializeController();

    if (wasStreaming && _onFrame != null) {
      await startImageStream(_onFrame!);
    }

    notifyListeners();
    print('Switched to camera: ${_currentCamera!.name}');
  }

  /// Start image stream for real-time processing
  /// 
  /// [onFrame] - Callback function for each camera frame
  Future<void> startImageStream(void Function(CameraImage) onFrame) async {
    if (_controller == null || !_controller!.value.isInitialized) {
      throw Exception('Camera not initialized');
    }

    if (_state == CameraState.streaming) {
      print('Already streaming');
      return;
    }

    _onFrame = onFrame;
    
    await _controller!.startImageStream((CameraImage image) {
      // Rate limiting to target FPS
      final DateTime now = DateTime.now();
      final int elapsed = now.difference(_lastFrameTime).inMilliseconds;
      
      if (elapsed < _minFrameIntervalMs || _isProcessingFrame) {
        return;
      }
      
      _lastFrameTime = now;
      _isProcessingFrame = true;
      
      // Call the frame handler
      try {
        _onFrame?.call(image);
      } finally {
        _isProcessingFrame = false;
      }
    });

    _setState(CameraState.streaming);
    print('Image stream started');
  }

  /// Mark frame processing as complete
  void frameProcessed() {
    _isProcessingFrame = false;
  }

  /// Stop image stream
  Future<void> stopImageStream() async {
    if (_controller == null || !_controller!.value.isStreamingImages) {
      return;
    }

    await _controller!.stopImageStream();
    _setState(CameraState.ready);
    print('Image stream stopped');
  }

  /// Take a picture and return the file path
  Future<XFile?> takePicture() async {
    if (_controller == null || !_controller!.value.isInitialized) {
      throw Exception('Camera not initialized');
    }

    if (_controller!.value.isTakingPicture) {
      return null;
    }

    try {
      // Pause stream if active
      final bool wasStreaming = isStreaming;
      if (wasStreaming) {
        await stopImageStream();
      }

      final XFile file = await _controller!.takePicture();

      // Resume stream if it was active
      if (wasStreaming && _onFrame != null) {
        await startImageStream(_onFrame!);
      }

      return file;
    } catch (e) {
      print('Error taking picture: $e');
      rethrow;
    }
  }

  /// Pause camera preview
  Future<void> pause() async {
    if (_state == CameraState.streaming) {
      await stopImageStream();
    }
    _setState(CameraState.paused);
    notifyListeners();
  }

  /// Resume camera preview
  Future<void> resume() async {
    if (_controller != null && !_controller!.value.isInitialized) {
      await _initializeController();
    }
    
    if (_onFrame != null) {
      await startImageStream(_onFrame!);
    } else {
      _setState(CameraState.ready);
    }
    
    notifyListeners();
  }

  /// Set flash mode
  Future<void> setFlashMode(FlashMode mode) async {
    if (_controller == null) return;
    
    try {
      await _controller!.setFlashMode(mode);
      notifyListeners();
    } catch (e) {
      print('Could not set flash mode: $e');
    }
  }

  /// Get current flash mode
  FlashMode? get flashMode => _controller?.value.flashMode;

  /// Toggle flash between off and torch
  Future<void> toggleFlash() async {
    if (_controller == null) return;
    
    final FlashMode current = _controller!.value.flashMode;
    final FlashMode next = current == FlashMode.off ? FlashMode.torch : FlashMode.off;
    await setFlashMode(next);
  }

  /// Set zoom level (0.0 to 1.0)
  Future<void> setZoom(double level) async {
    if (_controller == null) return;
    
    final double maxZoom = await _controller!.getMaxZoomLevel();
    final double minZoom = await _controller!.getMinZoomLevel();
    final double zoom = minZoom + (maxZoom - minZoom) * level.clamp(0.0, 1.0);
    
    await _controller!.setZoomLevel(zoom);
  }

  void _setState(CameraState newState) {
    _state = newState;
    notifyListeners();
  }

  /// Camera preview aspect ratio
  double get aspectRatio {
    if (_controller == null || !_controller!.value.isInitialized) {
      return 16 / 9;
    }
    return _controller!.value.aspectRatio;
  }

  /// Camera preview widget
  Widget buildPreview() {
    if (_controller == null || !_controller!.value.isInitialized) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }
    return CameraPreview(_controller!);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
    print('CameraService disposed');
  }
}
