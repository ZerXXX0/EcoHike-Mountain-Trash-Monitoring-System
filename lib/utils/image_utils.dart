/// Image utility functions for preprocessing and handling camera frames
/// 
/// Provides functions for:
/// - Resizing images for model input
/// - Normalizing pixel values
/// - Converting between image formats
/// - Saving compressed thumbnails

import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

/// Configuration for image preprocessing
class ImageConfig {
  /// Model input size (assuming square input)
  static const int modelInputSize = 640;
  
  /// Thumbnail size for storage
  static const int thumbnailSize = 200;
  
  /// JPEG quality for saved images
  static const int fullImageQuality = 85;
  static const int thumbnailQuality = 70;
  
  /// Normalization parameters (ImageNet standard)
  static const List<double> mean = [0.485, 0.456, 0.406];
  static const List<double> std = [0.229, 0.224, 0.225];
}

class ImageUtils {
  /// Convert CameraImage (YUV420) to img.Image (RGB)
  static img.Image? convertCameraImage(CameraImage cameraImage) {
    try {
      // Handle different image formats
      switch (cameraImage.format.group) {
        case ImageFormatGroup.yuv420:
          return _convertYUV420(cameraImage);
        case ImageFormatGroup.bgra8888:
          return _convertBGRA8888(cameraImage);
        default:
          print('Unsupported image format: ${cameraImage.format.group}');
          return null;
      }
    } catch (e) {
      print('Error converting camera image: $e');
      return null;
    }
  }

  /// Convert YUV420 format to RGB
  static img.Image _convertYUV420(CameraImage cameraImage) {
    final int width = cameraImage.width;
    final int height = cameraImage.height;
    
    final img.Image image = img.Image(width: width, height: height);
    
    final Uint8List yPlane = cameraImage.planes[0].bytes;
    final Uint8List uPlane = cameraImage.planes[1].bytes;
    final Uint8List vPlane = cameraImage.planes[2].bytes;
    
    final int yRowStride = cameraImage.planes[0].bytesPerRow;
    final int uvRowStride = cameraImage.planes[1].bytesPerRow;
    final int uvPixelStride = cameraImage.planes[1].bytesPerPixel ?? 1;

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final int yIndex = y * yRowStride + x;
        final int uvIndex = (y ~/ 2) * uvRowStride + (x ~/ 2) * uvPixelStride;
        
        final int yValue = yPlane[yIndex];
        final int uValue = uPlane[uvIndex];
        final int vValue = vPlane[uvIndex];
        
        // YUV to RGB conversion
        int r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
        int g = (yValue - 0.344136 * (uValue - 128) - 0.714136 * (vValue - 128))
            .round()
            .clamp(0, 255);
        int b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);
        
        image.setPixelRgb(x, y, r, g, b);
      }
    }
    
    return image;
  }

  /// Convert BGRA8888 format to RGB
  static img.Image _convertBGRA8888(CameraImage cameraImage) {
    final int width = cameraImage.width;
    final int height = cameraImage.height;
    final Uint8List bytes = cameraImage.planes[0].bytes;
    
    final img.Image image = img.Image(width: width, height: height);
    
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final int index = (y * width + x) * 4;
        final int b = bytes[index];
        final int g = bytes[index + 1];
        final int r = bytes[index + 2];
        image.setPixelRgb(x, y, r, g, b);
      }
    }
    
    return image;
  }

  /// Resize image for model input with letterboxing (maintains aspect ratio)
  static img.Image resizeForModel(img.Image image, {int targetSize = 640}) {
    final int originalWidth = image.width;
    final int originalHeight = image.height;
    
    // Calculate scale to fit in target size while maintaining aspect ratio
    final double scale = (targetSize / originalWidth) < (targetSize / originalHeight)
        ? targetSize / originalWidth
        : targetSize / originalHeight;
    
    final int newWidth = (originalWidth * scale).round();
    final int newHeight = (originalHeight * scale).round();
    
    // Resize the image
    final img.Image resized = img.copyResize(
      image,
      width: newWidth,
      height: newHeight,
      interpolation: img.Interpolation.linear,
    );
    
    // Create letterboxed image with gray padding
    final img.Image letterboxed = img.Image(
      width: targetSize,
      height: targetSize,
    );
    
    // Fill with gray (114, 114, 114 is common for YOLO)
    img.fill(letterboxed, color: img.ColorRgb8(114, 114, 114));
    
    // Calculate offset for centering
    final int offsetX = (targetSize - newWidth) ~/ 2;
    final int offsetY = (targetSize - newHeight) ~/ 2;
    
    // Composite resized image onto letterboxed canvas
    img.compositeImage(letterboxed, resized, dstX: offsetX, dstY: offsetY);
    
    return letterboxed;
  }

  /// Convert image to normalized Float32List for model input
  /// Output shape: [1, height, width, 3] flattened
  static Float32List imageToFloat32List(
    img.Image image, {
    bool normalize = true,
    bool useImageNetNorm = false,
  }) {
    final int width = image.width;
    final int height = image.height;
    final Float32List input = Float32List(1 * height * width * 3);
    
    int pixelIndex = 0;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final pixel = image.getPixel(x, y);
        
        double r = pixel.r.toDouble();
        double g = pixel.g.toDouble();
        double b = pixel.b.toDouble();
        
        if (normalize) {
          // Normalize to 0-1 range
          r /= 255.0;
          g /= 255.0;
          b /= 255.0;
          
          if (useImageNetNorm) {
            // Apply ImageNet normalization
            r = (r - ImageConfig.mean[0]) / ImageConfig.std[0];
            g = (g - ImageConfig.mean[1]) / ImageConfig.std[1];
            b = (b - ImageConfig.mean[2]) / ImageConfig.std[2];
          }
        }
        
        // NHWC format: batch, height, width, channels
        input[pixelIndex++] = r;
        input[pixelIndex++] = g;
        input[pixelIndex++] = b;
      }
    }
    
    return input;
  }

  /// Get letterbox transform parameters for coordinate mapping
  static LetterboxInfo getLetterboxInfo(
    int originalWidth,
    int originalHeight,
    int targetSize,
  ) {
    final double scale = (targetSize / originalWidth) < (targetSize / originalHeight)
        ? targetSize / originalWidth
        : targetSize / originalHeight;
    
    final int newWidth = (originalWidth * scale).round();
    final int newHeight = (originalHeight * scale).round();
    final int offsetX = (targetSize - newWidth) ~/ 2;
    final int offsetY = (targetSize - newHeight) ~/ 2;
    
    return LetterboxInfo(
      scale: scale,
      offsetX: offsetX,
      offsetY: offsetY,
      newWidth: newWidth,
      newHeight: newHeight,
    );
  }

  /// Save image to app storage
  static Future<String> saveImage(
    img.Image image,
    String filename, {
    int quality = 85,
    String? subDirectory,
  }) async {
    final Directory appDir = await getApplicationDocumentsDirectory();
    final String imagesDir = subDirectory != null
        ? path.join(appDir.path, 'images', subDirectory)
        : path.join(appDir.path, 'images');
    
    // Create directory if needed
    final Directory dir = Directory(imagesDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    
    final String filePath = path.join(imagesDir, filename);
    final Uint8List jpegBytes = img.encodeJpg(image, quality: quality);
    
    final File file = File(filePath);
    await file.writeAsBytes(jpegBytes);
    
    return filePath;
  }

  /// Create and save thumbnail
  static Future<String> saveThumbnail(
    img.Image image,
    String filename, {
    int size = 200,
    int quality = 70,
  }) async {
    final img.Image thumbnail = img.copyResize(
      image,
      width: size,
      height: size,
      interpolation: img.Interpolation.linear,
    );
    
    return saveImage(
      thumbnail,
      'thumb_$filename',
      quality: quality,
      subDirectory: 'thumbnails',
    );
  }

  /// Load image from file path
  static Future<img.Image?> loadImage(String filePath) async {
    try {
      final File file = File(filePath);
      if (!await file.exists()) {
        print('Image file not found: $filePath');
        return null;
      }
      
      final Uint8List bytes = await file.readAsBytes();
      return img.decodeImage(bytes);
    } catch (e) {
      print('Error loading image: $e');
      return null;
    }
  }

  /// Calculate storage size of images directory
  static Future<int> getImagesStorageSize() async {
    final Directory appDir = await getApplicationDocumentsDirectory();
    final Directory imagesDir = Directory(path.join(appDir.path, 'images'));
    
    if (!await imagesDir.exists()) {
      return 0;
    }
    
    int totalSize = 0;
    await for (final FileSystemEntity entity
        in imagesDir.list(recursive: true)) {
      if (entity is File) {
        totalSize += await entity.length();
      }
    }
    
    return totalSize;
  }

  /// Format bytes to human-readable string
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Delete image file
  static Future<bool> deleteImage(String filePath) async {
    try {
      final File file = File(filePath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      print('Error deleting image: $e');
      return false;
    }
  }

  /// Read image file as base64 for API sync
  static Future<String?> imageToBase64(String filePath) async {
    try {
      final File file = File(filePath);
      if (!await file.exists()) return null;
      
      final Uint8List bytes = await file.readAsBytes();
      return base64Encode(bytes);
    } catch (e) {
      print('Error converting image to base64: $e');
      return null;
    }
  }
}

/// Letterbox transformation info for coordinate mapping
class LetterboxInfo {
  final double scale;
  final int offsetX;
  final int offsetY;
  final int newWidth;
  final int newHeight;

  const LetterboxInfo({
    required this.scale,
    required this.offsetX,
    required this.offsetY,
    required this.newWidth,
    required this.newHeight,
  });

  /// Convert model coordinates back to original image coordinates
  double toOriginalX(double modelX, int modelSize) {
    return (modelX * modelSize - offsetX) / scale;
  }

  double toOriginalY(double modelY, int modelSize) {
    return (modelY * modelSize - offsetY) / scale;
  }

  double toOriginalWidth(double modelWidth, int modelSize) {
    return (modelWidth * modelSize) / scale;
  }

  double toOriginalHeight(double modelHeight, int modelSize) {
    return (modelHeight * modelSize) / scale;
  }
}

// Base64 encoding helper
String base64Encode(Uint8List bytes) {
  const String chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  final StringBuffer result = StringBuffer();

  for (int i = 0; i < bytes.length; i += 3) {
    int b1 = bytes[i];
    int b2 = i + 1 < bytes.length ? bytes[i + 1] : 0;
    int b3 = i + 2 < bytes.length ? bytes[i + 2] : 0;

    result.write(chars[(b1 >> 2) & 0x3F]);
    result.write(chars[((b1 << 4) | (b2 >> 4)) & 0x3F]);
    result.write(i + 1 < bytes.length ? chars[((b2 << 2) | (b3 >> 6)) & 0x3F] : '=');
    result.write(i + 2 < bytes.length ? chars[b3 & 0x3F] : '=');
  }

  return result.toString();
}
