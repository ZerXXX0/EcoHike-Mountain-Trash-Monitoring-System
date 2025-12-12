/// Home Camera Screen - Main detection interface
/// 
/// Real-time camera preview with object detection overlay,
/// capture functionality, and quick access to history.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:image/image.dart' as img;

import '../models/detection_model.dart';
import '../services/camera_service.dart';
import '../services/detection_service.dart';
import '../services/tflite_service.dart';
import '../services/db_service.dart';
import '../services/gps_service.dart';
import '../services/connectivity_service.dart';
import '../services/sync_service.dart';
import '../utils/image_utils.dart';
import '../widgets/bounding_box_painter.dart';
import '../widgets/detection_chip.dart';
import '../widgets/status_indicator.dart';
import 'history_screen.dart';
import 'settings_screen.dart';

class HomeCameraScreen extends StatefulWidget {
  const HomeCameraScreen({super.key});

  @override
  State<HomeCameraScreen> createState() => _HomeCameraScreenState();
}

class _HomeCameraScreenState extends State<HomeCameraScreen>
    with WidgetsBindingObserver {
  bool _isDetecting = false;
  bool _isCapturing = false;
  List<Detection> _currentDetections = [];
  double _fps = 0;
  double _inferenceTime = 0;
  int _frameCount = 0;
  DateTime _lastFpsUpdate = DateTime.now();
  
  // Services
  late CameraService _cameraService;
  late TfliteService _tfliteService;
  late DbService _dbService;
  late GpsService _gpsService;
  late ConnectivityService _connectivityService;
  late SyncService _syncService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cameraService = Provider.of<CameraService>(context, listen: false);
    _tfliteService = Provider.of<TfliteService>(context, listen: false);
    _dbService = Provider.of<DbService>(context, listen: false);
    _gpsService = Provider.of<GpsService>(context, listen: false);
    _connectivityService = Provider.of<ConnectivityService>(context, listen: false);
    _syncService = Provider.of<SyncService>(context, listen: false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_cameraService.isReady) return;
    
    if (state == AppLifecycleState.inactive) {
      _stopDetection();
    } else if (state == AppLifecycleState.resumed) {
      if (_isDetecting) {
        _startDetection();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopDetection();
    super.dispose();
  }

  Future<void> _startDetection() async {
    if (!_tfliteService.isInitialized) {
      _showSnackBar('AI model not loaded', isError: true);
      return;
    }

    if (!_cameraService.isReady) {
      _showSnackBar('Camera not ready', isError: true);
      return;
    }

    setState(() => _isDetecting = true);
    
    try {
      await _cameraService.startImageStream(_processFrame);
    } catch (e) {
      setState(() => _isDetecting = false);
      _showSnackBar('Failed to start detection: $e', isError: true);
    }
  }

  Future<void> _stopDetection() async {
    await _cameraService.stopImageStream();
    setState(() {
      _isDetecting = false;
      _currentDetections = [];
    });
  }

  void _processFrame(cameraImage) async {
    // Convert camera image
    final img.Image? image = ImageUtils.convertCameraImage(cameraImage);
    if (image == null) {
      _cameraService.frameProcessed();
      return;
    }

    try {
      // Run inference
      final result = await _tfliteService.runInference(image);
      
      // Update FPS
      _frameCount++;
      final now = DateTime.now();
      final elapsed = now.difference(_lastFpsUpdate).inMilliseconds;
      
      if (elapsed >= 1000) {
        setState(() {
          _fps = _frameCount * 1000 / elapsed;
          _inferenceTime = result.totalTimeMs.toDouble();
          _currentDetections = result.detections;
        });
        _frameCount = 0;
        _lastFpsUpdate = now;
      } else {
        setState(() {
          _currentDetections = result.detections;
          _inferenceTime = result.totalTimeMs.toDouble();
        });
      }
    } catch (e) {
      debugPrint('Inference error: $e');
    } finally {
      _cameraService.frameProcessed();
    }
  }

  Future<void> _captureAndSave() async {
    if (_isCapturing) return;
    if (_currentDetections.isEmpty) {
      _showSnackBar('No trash detected to save');
      return;
    }

    setState(() => _isCapturing = true);

    try {
      // Pause detection briefly for capture
      final wasDetecting = _isDetecting;
      if (wasDetecting) {
        await _cameraService.stopImageStream();
      }

      // Take picture
      final xFile = await _cameraService.takePicture();
      if (xFile == null) {
        throw Exception('Failed to capture image');
      }

      // Load and process image
      final img.Image? capturedImage = await ImageUtils.loadImage(xFile.path);
      if (capturedImage == null) {
        throw Exception('Failed to load captured image');
      }

      // Run final inference on captured image
      final result = await _tfliteService.runInference(capturedImage);
      
      // Get GPS location
      final gpsLocation = await _gpsService.getLocationForDetection();

      // Save each detection
      final uuid = const Uuid();
      final now = DateTime.now();
      final dateFolder = '${now.year}/${now.month}/${now.day}';

      for (final detection in result.detections) {
        final String id = uuid.v4();
        final String filename = '${id}_${now.millisecondsSinceEpoch}.jpg';
        
        // Save full image
        final String imagePath = await ImageUtils.saveImage(
          capturedImage,
          filename,
          subDirectory: dateFolder,
        );
        
        // Save thumbnail
        final String thumbnailPath = await ImageUtils.saveThumbnail(
          capturedImage,
          filename,
        );

        // Create record
        final record = DetectionRecord(
          id: id,
          timestamp: now,
          latitude: gpsLocation?.latitude,
          longitude: gpsLocation?.longitude,
          confidence: detection.confidence,
          classId: detection.classId,
          imagePath: imagePath,
          thumbnailPath: thumbnailPath,
          syncStatus: SyncStatus.pending,
          createdAt: now,
          bbox: detection.bbox,
        );

        // Save to database
        await _dbService.insertDetection(record);
      }

      _showSnackBar(
        '${result.detections.length} detection(s) saved',
        icon: Icons.check_circle,
      );

      // Resume detection
      if (wasDetecting) {
        await _cameraService.startImageStream(_processFrame);
      }

    } catch (e) {
      _showSnackBar('Save failed: $e', isError: true);
    } finally {
      setState(() => _isCapturing = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false, IconData? icon}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
            ],
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError ? Colors.red : const Color(0xFF4CAF50),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Camera Preview
            _buildCameraPreview(),
            
            // Detection Overlay
            if (_currentDetections.isNotEmpty)
              _buildDetectionOverlay(),
            
            // Top Bar
            _buildTopBar(),
            
            // Bottom Controls
            _buildBottomControls(),
            
            // Detection Chips
            if (_currentDetections.isNotEmpty)
              _buildDetectionChips(),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraPreview() {
    return Consumer<CameraService>(
      builder: (context, camera, _) {
        if (!camera.isReady) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 16),
                Text(
                  'Initializing camera...',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          );
        }
        
        return Center(child: camera.buildPreview());
      },
    );
  }

  Widget _buildDetectionOverlay() {
    final controller = _cameraService.controller;
    if (controller == null) return const SizedBox.shrink();
    
    return Positioned.fill(
      child: DetectionOverlay(
        detections: _currentDetections,
        imageSize: Size(
          controller.value.previewSize?.height ?? 640,
          controller.value.previewSize?.width ?? 480,
        ),
        mirrorHorizontal: _cameraService.isFrontCamera,
      ),
    );
  }

  Widget _buildTopBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withOpacity(0.7),
              Colors.transparent,
            ],
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                // App Title
                const Text(
                  'MTM',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                
                // Flash Toggle
                IconButton(
                  icon: Icon(
                    _cameraService.flashMode == FlashMode.torch
                        ? Icons.flash_on
                        : Icons.flash_off,
                    color: Colors.white,
                  ),
                  onPressed: () => _cameraService.toggleFlash(),
                ),
                
                // Switch Camera
                IconButton(
                  icon: const Icon(Icons.flip_camera_ios, color: Colors.white),
                  onPressed: () => _cameraService.switchCamera(),
                ),
                
                // Settings
                IconButton(
                  icon: const Icon(Icons.settings, color: Colors.white),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
              ],
            ),
            
            // Status Bar
            const SizedBox(height: 8),
            Consumer4<ConnectivityService, SyncService, GpsService, TfliteService>(
              builder: (context, conn, sync, gps, tflite, _) {
                return StatusBar(
                  connectivity: conn.status,
                  syncState: sync.state,
                  pendingSync: sync.pendingCount,
                  gpsPermission: gps.permissionStatus,
                  hasGpsLocation: gps.lastLocation != null,
                  gpsAccuracy: gps.lastLocation?.accuracy,
                  fps: _isDetecting ? _fps : null,
                  inferenceTime: _isDetecting ? _inferenceTime : null,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withOpacity(0.8),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // History Button
            _buildCircleButton(
              icon: Icons.history,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HistoryScreen()),
              ),
              size: 56,
            ),
            
            // Capture Button
            _buildCaptureButton(),
            
            // Detection Toggle
            _buildCircleButton(
              icon: _isDetecting ? Icons.stop : Icons.play_arrow,
              onPressed: _isDetecting ? _stopDetection : _startDetection,
              size: 56,
              color: _isDetecting ? Colors.red : const Color(0xFF4CAF50),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCaptureButton() {
    return GestureDetector(
      onTap: _isCapturing ? null : _captureAndSave,
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
          color: _isCapturing
              ? Colors.grey
              : _currentDetections.isEmpty
                  ? Colors.white.withOpacity(0.3)
                  : Colors.white,
        ),
        child: _isCapturing
            ? const Center(
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 3,
                  ),
                ),
              )
            : Center(
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _currentDetections.isEmpty
                        ? Colors.white.withOpacity(0.5)
                        : const Color(0xFF4CAF50),
                  ),
                  child: Icon(
                    Icons.camera_alt,
                    color: _currentDetections.isEmpty
                        ? Colors.white.withOpacity(0.7)
                        : Colors.white,
                    size: 30,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildCircleButton({
    required IconData icon,
    required VoidCallback onPressed,
    double size = 48,
    Color? color,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color ?? Colors.white.withOpacity(0.2),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.5),
      ),
    );
  }

  Widget _buildDetectionChips() {
    return Positioned(
      bottom: 140,
      left: 0,
      right: 0,
      child: Container(
        height: 40,
        child: DetectionChipList(
          detections: _currentDetections,
          compact: true,
        ),
      ),
    );
  }
}

// Helper extension for Consumer4
class Consumer4<A, B, C, D> extends StatelessWidget {
  final Widget Function(BuildContext, A, B, C, D, Widget?) builder;
  final Widget? child;

  const Consumer4({super.key, required this.builder, this.child});

  @override
  Widget build(BuildContext context) {
    return Consumer<A>(
      builder: (context, a, _) => Consumer<B>(
        builder: (context, b, _) => Consumer<C>(
          builder: (context, c, _) => Consumer<D>(
            builder: (context, d, _) => builder(context, a, b, c, d, child),
          ),
        ),
      ),
    );
  }
}
