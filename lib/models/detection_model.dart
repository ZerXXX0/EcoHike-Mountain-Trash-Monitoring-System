/// Detection Model - Represents a single trash detection with metadata
/// 
/// This model is used for both in-memory detections from TFLite inference
/// and persisted detections stored in SQLite database.

class BoundingBox {
  final double x; // Top-left x (0-1 normalized)
  final double y; // Top-left y (0-1 normalized)
  final double width; // Box width (0-1 normalized)
  final double height; // Box height (0-1 normalized)

  const BoundingBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  /// Convert to absolute pixel coordinates
  BoundingBox toAbsolute(double imageWidth, double imageHeight) {
    return BoundingBox(
      x: x * imageWidth,
      y: y * imageHeight,
      width: width * imageWidth,
      height: height * imageHeight,
    );
  }

  /// Calculate center point
  double get centerX => x + width / 2;
  double get centerY => y + height / 2;

  /// Calculate area for NMS
  double get area => width * height;

  /// Calculate IoU (Intersection over Union) with another box
  double iou(BoundingBox other) {
    final double intersectX1 = x > other.x ? x : other.x;
    final double intersectY1 = y > other.y ? y : other.y;
    final double intersectX2 = (x + width) < (other.x + other.width)
        ? (x + width)
        : (other.x + other.width);
    final double intersectY2 = (y + height) < (other.y + other.height)
        ? (y + height)
        : (other.y + other.height);

    if (intersectX2 <= intersectX1 || intersectY2 <= intersectY1) {
      return 0.0;
    }

    final double intersectionArea =
        (intersectX2 - intersectX1) * (intersectY2 - intersectY1);
    final double unionArea = area + other.area - intersectionArea;

    return intersectionArea / unionArea;
  }

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'width': width,
        'height': height,
      };

  factory BoundingBox.fromJson(Map<String, dynamic> json) => BoundingBox(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
      );

  @override
  String toString() =>
      'BoundingBox(x: ${x.toStringAsFixed(3)}, y: ${y.toStringAsFixed(3)}, '
      'w: ${width.toStringAsFixed(3)}, h: ${height.toStringAsFixed(3)})';
}

/// Trash class labels - customize based on your model's training classes
class TrashClass {
  static const int plasticBottle = 0;
  static const int plasticBag = 1;
  static const int paper = 2;
  static const int cardboard = 3;
  static const int metalCan = 4;
  static const int glassBottle = 5;
  static const int foodWrapper = 6;
  static const int cigarette = 7;
  static const int other = 8;

  static const List<String> labels = [
    'Plastic Bottle',
    'Plastic Bag',
    'Paper',
    'Cardboard',
    'Metal Can',
    'Glass Bottle',
    'Food Wrapper',
    'Cigarette',
    'Other Trash',
  ];

  static String getLabel(int classId) {
    if (classId >= 0 && classId < labels.length) {
      return labels[classId];
    }
    return 'Unknown';
  }

  static int get count => labels.length;
}

/// Single detection result from inference
class Detection {
  final BoundingBox bbox;
  final int classId;
  final double confidence;

  const Detection({
    required this.bbox,
    required this.classId,
    required this.confidence,
  });

  String get className => TrashClass.getLabel(classId);

  Map<String, dynamic> toJson() => {
        'bbox': bbox.toJson(),
        'classId': classId,
        'confidence': confidence,
      };

  factory Detection.fromJson(Map<String, dynamic> json) => Detection(
        bbox: BoundingBox.fromJson(json['bbox'] as Map<String, dynamic>),
        classId: json['classId'] as int,
        confidence: (json['confidence'] as num).toDouble(),
      );

  @override
  String toString() =>
      'Detection($className, conf: ${(confidence * 100).toStringAsFixed(1)}%, $bbox)';
}

/// Sync status for database records
enum SyncStatus {
  pending,
  syncing,
  synced,
  failed,
}

/// Persisted detection model for SQLite storage
class DetectionRecord {
  final String id;
  final DateTime timestamp;
  final double? latitude;
  final double? longitude;
  final double confidence;
  final int classId;
  final String imagePath;
  final String? thumbnailPath;
  final SyncStatus syncStatus;
  final String? deviceId;
  final DateTime createdAt;
  final BoundingBox bbox;

  const DetectionRecord({
    required this.id,
    required this.timestamp,
    this.latitude,
    this.longitude,
    required this.confidence,
    required this.classId,
    required this.imagePath,
    this.thumbnailPath,
    this.syncStatus = SyncStatus.pending,
    this.deviceId,
    required this.createdAt,
    required this.bbox,
  });

  String get className => TrashClass.getLabel(classId);

  bool get hasLocation => latitude != null && longitude != null;

  bool get isSynced => syncStatus == SyncStatus.synced;

  /// Convert to Map for SQLite storage
  Map<String, dynamic> toMap() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
        'confidence': confidence,
        'class_id': classId,
        'image_path': imagePath,
        'thumbnail_path': thumbnailPath,
        'sync_status': syncStatus.index,
        'device_id': deviceId,
        'created_at': createdAt.toIso8601String(),
        'bbox_x': bbox.x,
        'bbox_y': bbox.y,
        'bbox_width': bbox.width,
        'bbox_height': bbox.height,
      };

  /// Create from SQLite Map
  factory DetectionRecord.fromMap(Map<String, dynamic> map) => DetectionRecord(
        id: map['id'] as String,
        timestamp: DateTime.parse(map['timestamp'] as String),
        latitude: map['latitude'] as double?,
        longitude: map['longitude'] as double?,
        confidence: (map['confidence'] as num).toDouble(),
        classId: map['class_id'] as int,
        imagePath: map['image_path'] as String,
        thumbnailPath: map['thumbnail_path'] as String?,
        syncStatus: SyncStatus.values[map['sync_status'] as int],
        deviceId: map['device_id'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
        bbox: BoundingBox(
          x: (map['bbox_x'] as num).toDouble(),
          y: (map['bbox_y'] as num).toDouble(),
          width: (map['bbox_width'] as num).toDouble(),
          height: (map['bbox_height'] as num).toDouble(),
        ),
      );

  /// Create a copy with updated fields
  DetectionRecord copyWith({
    String? id,
    DateTime? timestamp,
    double? latitude,
    double? longitude,
    double? confidence,
    int? classId,
    String? imagePath,
    String? thumbnailPath,
    SyncStatus? syncStatus,
    String? deviceId,
    DateTime? createdAt,
    BoundingBox? bbox,
  }) {
    return DetectionRecord(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      confidence: confidence ?? this.confidence,
      classId: classId ?? this.classId,
      imagePath: imagePath ?? this.imagePath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      syncStatus: syncStatus ?? this.syncStatus,
      deviceId: deviceId ?? this.deviceId,
      createdAt: createdAt ?? this.createdAt,
      bbox: bbox ?? this.bbox,
    );
  }

  /// Convert to JSON for API sync
  Map<String, dynamic> toSyncJson() => {
        'local_id': id,
        'timestamp': timestamp.toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
        'confidence': confidence,
        'class_id': classId,
        'class_name': className,
        'bbox': bbox.toJson(),
      };

  @override
  String toString() =>
      'DetectionRecord(id: $id, $className, synced: $isSynced)';
}

/// Filter options for history queries
class DetectionFilter {
  final DateTime? startDate;
  final DateTime? endDate;
  final List<int>? classIds;
  final SyncStatus? syncStatus;
  final double? minConfidence;
  final bool? hasLocation;

  const DetectionFilter({
    this.startDate,
    this.endDate,
    this.classIds,
    this.syncStatus,
    this.minConfidence,
    this.hasLocation,
  });

  bool get hasFilters =>
      startDate != null ||
      endDate != null ||
      classIds != null ||
      syncStatus != null ||
      minConfidence != null ||
      hasLocation != null;
}
