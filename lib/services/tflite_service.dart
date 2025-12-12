/// TFLite Service - Handles YOLOv12 model loading and inference
/// 
/// This service manages the TensorFlow Lite interpreter for running
/// object detection inference on camera frames.
/// 
/// IMPORTANT: Place your yolov12.tflite model at: assets/models/yolov12.tflite

import 'dart:typed_data';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

import '../models/detection_model.dart';
import '../utils/image_utils.dart';
import '../utils/nms.dart';

/// Model configuration - adjust based on your YOLOv12 model
class ModelConfig {
  /// Path to the TFLite model file in assets
  /// NOTE: You must place your yolov12.tflite file here
  static const String modelPath = 'assets/models/yolov12.tflite';
  
  /// Model input size (assuming square input)
  static const int inputSize = 640;
  
  /// Number of detection classes
  static const int numClasses = 9; // Adjust based on your model
  
  /// Confidence threshold for filtering detections
  static const double confidenceThreshold = 0.25;
  
  /// NMS IoU threshold
  static const double iouThreshold = 0.45;
  
  /// Maximum detections per frame
  static const int maxDetections = 100;
  
  /// Number of threads for inference
  static const int numThreads = 4;
  
  /// Use GPU delegate if available
  static const bool useGpuDelegate = true;
  
  /// Use NNAPI delegate on Android
  static const bool useNnapi = false;
}

/// TFLite inference result
class InferenceResult {
  final List<Detection> detections;
  final int inferenceTimeMs;
  final int preprocessTimeMs;
  final int postprocessTimeMs;

  const InferenceResult({
    required this.detections,
    required this.inferenceTimeMs,
    required this.preprocessTimeMs,
    required this.postprocessTimeMs,
  });

  int get totalTimeMs => preprocessTimeMs + inferenceTimeMs + postprocessTimeMs;

  @override
  String toString() =>
      'InferenceResult(${detections.length} detections, ${totalTimeMs}ms)';
}

/// TFLite service for running YOLOv12 inference
class TfliteService {
  Interpreter? _interpreter;
  List<int>? _inputShape;
  List<int>? _outputShape;
  bool _isInitialized = false;
  
  // Preallocated buffers for inference
  late Float32List _inputBuffer;
  late List<List<double>> _outputBuffer;

  /// Check if the model is loaded and ready
  bool get isInitialized => _isInitialized;

  /// Get input shape
  List<int>? get inputShape => _inputShape;

  /// Get output shape
  List<int>? get outputShape => _outputShape;

  /// Initialize the TFLite interpreter
  /// 
  /// Loads the model from assets and configures the interpreter.
  /// Must be called before running inference.
  Future<void> initialize() async {
    if (_isInitialized) {
      print('TfliteService already initialized');
      return;
    }

    try {
      print('Loading TFLite model from: ${ModelConfig.modelPath}');
      
      // Configure interpreter options
      final options = InterpreterOptions()
        ..threads = ModelConfig.numThreads;
      
      // Try to add GPU delegate for better performance
      if (ModelConfig.useGpuDelegate) {
        try {
          final gpuDelegate = GpuDelegateV2();
          options.addDelegate(gpuDelegate);
          print('GPU delegate added successfully');
        } catch (e) {
          print('GPU delegate not available: $e');
        }
      }
      
      // Load model from assets
      _interpreter = await Interpreter.fromAsset(
        ModelConfig.modelPath,
        options: options,
      );
      
      // Get input and output tensor info
      _inputShape = _interpreter!.getInputTensor(0).shape;
      _outputShape = _interpreter!.getOutputTensor(0).shape;
      
      print('Model loaded successfully');
      print('Input shape: $_inputShape');
      print('Output shape: $_outputShape');
      
      // Allocate input buffer
      final int inputSize = _inputShape!.reduce((a, b) => a * b);
      _inputBuffer = Float32List(inputSize);
      
      // Allocate output buffer based on output shape
      // YOLOv12 output is typically [1, num_boxes, 4 + num_classes]
      final int numBoxes = _outputShape![1];
      final int boxSize = _outputShape![2];
      _outputBuffer = List.generate(
        numBoxes,
        (_) => List.filled(boxSize, 0.0),
      );
      
      _isInitialized = true;
      print('TfliteService initialized');
      
    } catch (e) {
      print('Failed to initialize TFLite: $e');
      _isInitialized = false;
      rethrow;
    }
  }

  /// Run inference on an image
  /// 
  /// [image] - img.Image to run detection on
  /// Returns InferenceResult with detections and timing info
  Future<InferenceResult> runInference(img.Image image) async {
    if (!_isInitialized || _interpreter == null) {
      throw Exception('TfliteService not initialized. Call initialize() first.');
    }

    final Stopwatch preprocessTimer = Stopwatch()..start();
    
    // Preprocess image
    final img.Image resized = ImageUtils.resizeForModel(
      image,
      targetSize: ModelConfig.inputSize,
    );
    
    final Float32List input = ImageUtils.imageToFloat32List(
      resized,
      normalize: true,
      useImageNetNorm: false, // YOLO uses 0-1 normalization
    );
    
    preprocessTimer.stop();
    final int preprocessTime = preprocessTimer.elapsedMilliseconds;

    // Run inference
    final Stopwatch inferenceTimer = Stopwatch()..start();
    
    // Prepare output tensor
    final int numBoxes = _outputShape![1];
    final int boxSize = _outputShape![2];
    final List<List<List<double>>> output = [
      List.generate(numBoxes, (_) => List.filled(boxSize, 0.0))
    ];
    
    // Reshape input to match expected shape [1, H, W, 3]
    final List<List<List<List<double>>>> inputReshaped = _reshapeInput(
      input,
      ModelConfig.inputSize,
      ModelConfig.inputSize,
    );
    
    _interpreter!.run(inputReshaped, output);
    
    inferenceTimer.stop();
    final int inferenceTime = inferenceTimer.elapsedMilliseconds;

    // Postprocess output
    final Stopwatch postprocessTimer = Stopwatch()..start();
    
    final LetterboxInfo letterbox = ImageUtils.getLetterboxInfo(
      image.width,
      image.height,
      ModelConfig.inputSize,
    );
    
    final List<Detection> detections = _postprocess(
      output[0],
      letterbox,
      image.width,
      image.height,
    );
    
    postprocessTimer.stop();
    final int postprocessTime = postprocessTimer.elapsedMilliseconds;

    return InferenceResult(
      detections: detections,
      inferenceTimeMs: inferenceTime,
      preprocessTimeMs: preprocessTime,
      postprocessTimeMs: postprocessTime,
    );
  }

  /// Reshape flat input array to 4D tensor [1, H, W, 3]
  List<List<List<List<double>>>> _reshapeInput(
    Float32List flat,
    int height,
    int width,
  ) {
    return [
      List.generate(height, (y) {
        return List.generate(width, (x) {
          final int idx = (y * width + x) * 3;
          return [flat[idx], flat[idx + 1], flat[idx + 2]];
        });
      })
    ];
  }

  /// Postprocess YOLOv12 output
  /// 
  /// Decodes bounding boxes, applies confidence filtering, and performs NMS.
  List<Detection> _postprocess(
    List<List<double>> output,
    LetterboxInfo letterbox,
    int originalWidth,
    int originalHeight,
  ) {
    final List<Detection> rawDetections = [];
    
    // YOLOv12 output format: [num_boxes, 4 + num_classes]
    // Box format: [cx, cy, w, h, class1_conf, class2_conf, ...]
    
    for (int i = 0; i < output.length; i++) {
      final List<double> box = output[i];
      
      // Get class confidence scores (indices 4 onwards)
      double maxClassConf = 0.0;
      int maxClassId = 0;
      
      for (int c = 0; c < ModelConfig.numClasses; c++) {
        final double classConf = _sigmoid(box[4 + c]);
        if (classConf > maxClassConf) {
          maxClassConf = classConf;
          maxClassId = c;
        }
      }
      
      // Skip low confidence detections
      if (maxClassConf < ModelConfig.confidenceThreshold) {
        continue;
      }
      
      // Decode box coordinates (center format to corner format)
      final double cx = box[0];
      final double cy = box[1];
      final double w = box[2];
      final double h = box[3];
      
      // Convert from model coordinates to normalized 0-1 coordinates
      double x = (cx - w / 2) / ModelConfig.inputSize;
      double y = (cy - h / 2) / ModelConfig.inputSize;
      double width = w / ModelConfig.inputSize;
      double height = h / ModelConfig.inputSize;
      
      // Adjust for letterboxing
      x = letterbox.toOriginalX(x * ModelConfig.inputSize, ModelConfig.inputSize) / originalWidth;
      y = letterbox.toOriginalY(y * ModelConfig.inputSize, ModelConfig.inputSize) / originalHeight;
      width = letterbox.toOriginalWidth(width * ModelConfig.inputSize, ModelConfig.inputSize) / originalWidth;
      height = letterbox.toOriginalHeight(height * ModelConfig.inputSize, ModelConfig.inputSize) / originalHeight;
      
      // Clamp to valid range
      x = x.clamp(0.0, 1.0);
      y = y.clamp(0.0, 1.0);
      width = width.clamp(0.0, 1.0 - x);
      height = height.clamp(0.0, 1.0 - y);
      
      rawDetections.add(Detection(
        bbox: BoundingBox(x: x, y: y, width: width, height: height),
        classId: maxClassId,
        confidence: maxClassConf,
      ));
    }
    
    // Apply Non-Maximum Suppression
    return performClassAwareNMS(
      rawDetections,
      iouThreshold: ModelConfig.iouThreshold,
      confidenceThreshold: ModelConfig.confidenceThreshold,
      maxDetections: ModelConfig.maxDetections,
    );
  }

  /// Sigmoid activation function
  double _sigmoid(double x) {
    return 1.0 / (1.0 + _exp(-x));
  }

  /// Fast exponential function
  double _exp(double x) {
    // Clamp to prevent overflow
    x = x.clamp(-88.0, 88.0);
    
    // Use Taylor series for small values
    if (x.abs() < 0.01) return 1.0 + x;
    
    double result = 1.0;
    double term = 1.0;
    for (int i = 1; i <= 12; i++) {
      term *= x / i;
      result += term;
    }
    return result;
  }

  /// Get model info for display
  Map<String, dynamic> getModelInfo() {
    return {
      'modelPath': ModelConfig.modelPath,
      'inputSize': ModelConfig.inputSize,
      'numClasses': ModelConfig.numClasses,
      'inputShape': _inputShape,
      'outputShape': _outputShape,
      'isInitialized': _isInitialized,
    };
  }

  /// Release resources
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
    print('TfliteService disposed');
  }
}
