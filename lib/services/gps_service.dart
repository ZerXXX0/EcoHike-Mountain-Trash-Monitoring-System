/// GPS Service - Location services for detection geolocation
/// 
/// Provides GPS coordinates for each detection, handles permission
/// requests and graceful fallbacks for weak/unavailable GPS.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// GPS service configuration
class GpsConfig {
  /// Desired accuracy for location
  static const LocationAccuracy desiredAccuracy = LocationAccuracy.high;
  
  /// Timeout for location requests
  static const Duration timeout = Duration(seconds: 10);
  
  /// Distance filter in meters (minimum change to trigger update)
  static const int distanceFilter = 10;
  
  /// Maximum age of cached location to use (in milliseconds)
  static const int maxLocationAgeMs = 30000;
}

/// GPS location result
class GpsLocation {
  final double latitude;
  final double longitude;
  final double? altitude;
  final double? accuracy;
  final DateTime timestamp;

  const GpsLocation({
    required this.latitude,
    required this.longitude,
    this.altitude,
    this.accuracy,
    required this.timestamp,
  });

  /// Check if location is accurate enough for use
  bool get isAccurate => accuracy != null && accuracy! < 50;

  /// Create from Geolocator Position
  factory GpsLocation.fromPosition(Position position) {
    return GpsLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      accuracy: position.accuracy,
      timestamp: position.timestamp,
    );
  }

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'altitude': altitude,
        'accuracy': accuracy,
        'timestamp': timestamp.toIso8601String(),
      };

  @override
  String toString() =>
      'GpsLocation(lat: ${latitude.toStringAsFixed(6)}, lng: ${longitude.toStringAsFixed(6)}, acc: ${accuracy?.toStringAsFixed(1)}m)';
}

/// GPS permission status
enum GpsPermissionStatus {
  granted,
  denied,
  deniedForever,
  disabled,
  unknown,
}

/// GPS service for location management
class GpsService extends ChangeNotifier {
  bool _isInitialized = false;
  GpsPermissionStatus _permissionStatus = GpsPermissionStatus.unknown;
  GpsLocation? _lastLocation;
  StreamSubscription<Position>? _positionStream;
  bool _isTracking = false;

  /// Check if service is initialized
  bool get isInitialized => _isInitialized;

  /// Current permission status
  GpsPermissionStatus get permissionStatus => _permissionStatus;

  /// Check if location is available
  bool get isLocationAvailable =>
      _permissionStatus == GpsPermissionStatus.granted;

  /// Last known location
  GpsLocation? get lastLocation => _lastLocation;

  /// Check if actively tracking
  bool get isTracking => _isTracking;

  /// Initialize GPS service and check permissions
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Check if location services are enabled
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _permissionStatus = GpsPermissionStatus.disabled;
        _isInitialized = true;
        notifyListeners();
        print('GPS: Location services disabled');
        return;
      }

      // Check permission status
      LocationPermission permission = await Geolocator.checkPermission();
      
      if (permission == LocationPermission.denied) {
        // Request permission
        permission = await Geolocator.requestPermission();
      }

      _permissionStatus = _mapPermission(permission);
      _isInitialized = true;
      
      // Get initial location if permitted
      if (_permissionStatus == GpsPermissionStatus.granted) {
        await _getInitialLocation();
      }

      notifyListeners();
      print('GPS initialized: $_permissionStatus');
      
    } catch (e) {
      print('GPS initialization error: $e');
      _permissionStatus = GpsPermissionStatus.unknown;
      _isInitialized = true;
      notifyListeners();
    }
  }

  /// Map Geolocator permission to our enum
  GpsPermissionStatus _mapPermission(LocationPermission permission) {
    switch (permission) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return GpsPermissionStatus.granted;
      case LocationPermission.denied:
        return GpsPermissionStatus.denied;
      case LocationPermission.deniedForever:
        return GpsPermissionStatus.deniedForever;
      default:
        return GpsPermissionStatus.unknown;
    }
  }

  /// Get initial location
  Future<void> _getInitialLocation() async {
    try {
      // Try to get last known location first (fast)
      final Position? lastKnown = await Geolocator.getLastKnownPosition();
      
      if (lastKnown != null) {
        final int ageMs = DateTime.now()
            .difference(lastKnown.timestamp)
            .inMilliseconds;
        
        if (ageMs < GpsConfig.maxLocationAgeMs) {
          _lastLocation = GpsLocation.fromPosition(lastKnown);
          notifyListeners();
        }
      }

      // Get current position
      final Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: GpsConfig.desiredAccuracy,
        timeLimit: GpsConfig.timeout,
      );
      
      _lastLocation = GpsLocation.fromPosition(position);
      notifyListeners();
      
    } catch (e) {
      print('Error getting initial location: $e');
    }
  }

  /// Get current location
  /// 
  /// Returns null if location is unavailable or times out.
  Future<GpsLocation?> getCurrentLocation() async {
    if (_permissionStatus != GpsPermissionStatus.granted) {
      print('GPS permission not granted');
      return _lastLocation;
    }

    try {
      final Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: GpsConfig.desiredAccuracy,
        timeLimit: GpsConfig.timeout,
      );
      
      _lastLocation = GpsLocation.fromPosition(position);
      notifyListeners();
      return _lastLocation;
      
    } catch (e) {
      print('Error getting current location: $e');
      // Return last known location as fallback
      return _lastLocation;
    }
  }

  /// Get location with timeout and fallback
  /// 
  /// More aggressive about returning quickly, using cached location if fresh.
  Future<GpsLocation?> getLocationForDetection() async {
    // If we have a recent location, use it immediately
    if (_lastLocation != null) {
      final int ageMs = DateTime.now()
          .difference(_lastLocation!.timestamp)
          .inMilliseconds;
      
      if (ageMs < GpsConfig.maxLocationAgeMs) {
        return _lastLocation;
      }
    }

    // Try to get new location with short timeout
    return getCurrentLocation();
  }

  /// Start continuous location tracking
  Future<void> startTracking() async {
    if (_isTracking) return;
    
    if (_permissionStatus != GpsPermissionStatus.granted) {
      print('GPS permission not granted for tracking');
      return;
    }

    final LocationSettings locationSettings = LocationSettings(
      accuracy: GpsConfig.desiredAccuracy,
      distanceFilter: GpsConfig.distanceFilter,
    );

    _positionStream = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) {
        _lastLocation = GpsLocation.fromPosition(position);
        notifyListeners();
      },
      onError: (error) {
        print('Location stream error: $error');
      },
    );

    _isTracking = true;
    notifyListeners();
    print('GPS tracking started');
  }

  /// Stop continuous location tracking
  Future<void> stopTracking() async {
    await _positionStream?.cancel();
    _positionStream = null;
    _isTracking = false;
    notifyListeners();
    print('GPS tracking stopped');
  }

  /// Request permission
  Future<GpsPermissionStatus> requestPermission() async {
    try {
      LocationPermission permission = await Geolocator.requestPermission();
      _permissionStatus = _mapPermission(permission);
      notifyListeners();
      return _permissionStatus;
    } catch (e) {
      print('Error requesting permission: $e');
      return _permissionStatus;
    }
  }

  /// Open app settings (for denied forever case)
  Future<bool> openSettings() async {
    return await Geolocator.openAppSettings();
  }

  /// Open location settings (for disabled case)
  Future<bool> openLocationSettings() async {
    return await Geolocator.openLocationSettings();
  }

  /// Calculate distance between two locations (in meters)
  double distanceBetween(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    return Geolocator.distanceBetween(lat1, lng1, lat2, lng2);
  }

  /// Calculate bearing between two locations (in degrees)
  double bearingBetween(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    return Geolocator.bearingBetween(lat1, lng1, lat2, lng2);
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    super.dispose();
    print('GpsService disposed');
  }
}
