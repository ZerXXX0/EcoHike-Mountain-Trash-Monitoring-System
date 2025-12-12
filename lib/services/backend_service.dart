/// Backend Service - API communication with FastAPI backend
/// 
/// Handles all HTTP communication with the backend server including:
/// - Detection synchronization
/// - Data fetching for dashboard views
/// - API authentication

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/detection_model.dart';

/// Backend configuration
class BackendConfig {
  /// Base URL for the API - configure via environment or settings
  static String baseUrl = 'http://localhost:8000';
  
  /// API version prefix
  static const String apiPrefix = '/api/v1';
  
  /// Request timeout
  static const Duration timeout = Duration(seconds: 30);
  
  /// Maximum retries for failed requests
  static const int maxRetries = 3;
  
  /// Retry delay
  static const Duration retryDelay = Duration(seconds: 2);
  
  /// Preferences keys
  static const String apiKeyPref = 'api_key';
  static const String baseUrlPref = 'base_url';
  static const String deviceIdPref = 'device_id';
}

/// API response wrapper
class ApiResponse<T> {
  final bool success;
  final T? data;
  final String? error;
  final int? statusCode;

  const ApiResponse({
    required this.success,
    this.data,
    this.error,
    this.statusCode,
  });

  factory ApiResponse.success(T data, {int? statusCode}) => ApiResponse(
        success: true,
        data: data,
        statusCode: statusCode,
      );

  factory ApiResponse.failure(String error, {int? statusCode}) => ApiResponse(
        success: false,
        error: error,
        statusCode: statusCode,
      );
}

/// Sync result for batch uploads
class SyncResult {
  final int totalItems;
  final int successCount;
  final int failureCount;
  final List<String> successIds;
  final List<String> failedIds;
  final Map<String, String> errors;

  const SyncResult({
    required this.totalItems,
    required this.successCount,
    required this.failureCount,
    required this.successIds,
    required this.failedIds,
    required this.errors,
  });

  bool get allSucceeded => failureCount == 0;
  bool get anySucceeded => successCount > 0;
}

/// Backend API service
class BackendService extends ChangeNotifier {
  final http.Client _client = http.Client();
  String? _apiKey;
  String? _deviceId;
  bool _isInitialized = false;

  /// Is service initialized
  bool get isInitialized => _isInitialized;

  /// Is API key configured
  bool get hasApiKey => _apiKey != null && _apiKey!.isNotEmpty;

  /// Current device ID
  String? get deviceId => _deviceId;

  /// Full API URL
  String get apiUrl => '${BackendConfig.baseUrl}${BackendConfig.apiPrefix}';

  /// Initialize service with stored credentials
  Future<void> initialize() async {
    if (_isInitialized) return;

    final prefs = await SharedPreferences.getInstance();
    
    _apiKey = prefs.getString(BackendConfig.apiKeyPref);
    _deviceId = prefs.getString(BackendConfig.deviceIdPref);
    
    final String? storedBaseUrl = prefs.getString(BackendConfig.baseUrlPref);
    if (storedBaseUrl != null && storedBaseUrl.isNotEmpty) {
      BackendConfig.baseUrl = storedBaseUrl;
    }
    
    // Generate device ID if not present
    if (_deviceId == null) {
      _deviceId = _generateDeviceId();
      await prefs.setString(BackendConfig.deviceIdPref, _deviceId!);
    }

    _isInitialized = true;
    print('BackendService initialized');
    print('  API URL: $apiUrl');
    print('  Device ID: $_deviceId');
    print('  Has API Key: $hasApiKey');
  }

  /// Generate unique device identifier
  String _generateDeviceId() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final random = now % 100000;
    return 'device_${now}_$random';
  }

  /// Set API key
  Future<void> setApiKey(String apiKey) async {
    _apiKey = apiKey;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(BackendConfig.apiKeyPref, apiKey);
    notifyListeners();
  }

  /// Set base URL
  Future<void> setBaseUrl(String url) async {
    BackendConfig.baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(BackendConfig.baseUrlPref, url);
    notifyListeners();
  }

  /// Get request headers
  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (_apiKey != null) 'X-API-Key': _apiKey!,
        if (_deviceId != null) 'X-Device-ID': _deviceId!,
      };

  /// Sync detections to backend
  /// 
  /// [records] - List of detection records to sync
  /// [getImageBase64] - Function to get base64 image data for a record
  Future<SyncResult> syncDetections(
    List<DetectionRecord> records,
    Future<String?> Function(DetectionRecord) getImageBase64,
  ) async {
    if (records.isEmpty) {
      return const SyncResult(
        totalItems: 0,
        successCount: 0,
        failureCount: 0,
        successIds: [],
        failedIds: [],
        errors: {},
      );
    }

    final List<String> successIds = [];
    final List<String> failedIds = [];
    final Map<String, String> errors = {};

    // Build detection payload
    final List<Map<String, dynamic>> detections = [];
    
    for (final record in records) {
      final String? imageBase64 = await getImageBase64(record);
      
      detections.add({
        'local_id': record.id,
        'timestamp': record.timestamp.toIso8601String(),
        'latitude': record.latitude,
        'longitude': record.longitude,
        'confidence': record.confidence,
        'class_id': record.classId,
        'class_name': record.className,
        'bbox': record.bbox.toJson(),
        'image_base64': imageBase64,
      });
    }

    final Map<String, dynamic> payload = {
      'device_id': _deviceId,
      'detections': detections,
    };

    try {
      final response = await _post('/sync', payload);
      
      if (response.success && response.data != null) {
        // Parse response for individual results
        final Map<String, dynamic> data = response.data as Map<String, dynamic>;
        final List<dynamic> results = data['results'] ?? [];
        
        for (int i = 0; i < results.length && i < records.length; i++) {
          final result = results[i];
          final record = records[i];
          
          if (result['success'] == true) {
            successIds.add(record.id);
          } else {
            failedIds.add(record.id);
            errors[record.id] = result['error'] ?? 'Unknown error';
          }
        }
      } else {
        // All failed
        for (final record in records) {
          failedIds.add(record.id);
          errors[record.id] = response.error ?? 'Sync request failed';
        }
      }
    } catch (e) {
      for (final record in records) {
        failedIds.add(record.id);
        errors[record.id] = e.toString();
      }
    }

    return SyncResult(
      totalItems: records.length,
      successCount: successIds.length,
      failureCount: failedIds.length,
      successIds: successIds,
      failedIds: failedIds,
      errors: errors,
    );
  }

  /// Test connection to backend
  Future<ApiResponse<Map<String, dynamic>>> testConnection() async {
    try {
      final response = await _client
          .get(
            Uri.parse('${BackendConfig.baseUrl}/health'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        return ApiResponse.success(
          jsonDecode(response.body) as Map<String, dynamic>,
          statusCode: response.statusCode,
        );
      } else {
        return ApiResponse.failure(
          'Connection failed: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      return ApiResponse.failure('Connection error: $e');
    }
  }

  /// GET request helper
  Future<ApiResponse<dynamic>> _get(String endpoint, {Map<String, String>? params}) async {
    try {
      Uri uri = Uri.parse('$apiUrl$endpoint');
      if (params != null && params.isNotEmpty) {
        uri = uri.replace(queryParameters: params);
      }

      final response = await _client
          .get(uri, headers: _headers)
          .timeout(BackendConfig.timeout);

      return _handleResponse(response);
    } catch (e) {
      return ApiResponse.failure(e.toString());
    }
  }

  /// POST request helper
  Future<ApiResponse<dynamic>> _post(String endpoint, dynamic body) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$apiUrl$endpoint'),
            headers: _headers,
            body: jsonEncode(body),
          )
          .timeout(BackendConfig.timeout);

      return _handleResponse(response);
    } catch (e) {
      return ApiResponse.failure(e.toString());
    }
  }

  /// Handle HTTP response
  ApiResponse<dynamic> _handleResponse(http.Response response) {
    try {
      final dynamic body = jsonDecode(response.body);
      
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse.success(body, statusCode: response.statusCode);
      } else {
        final String error = body is Map ? (body['detail'] ?? body['error'] ?? 'Request failed') : 'Request failed';
        return ApiResponse.failure(error, statusCode: response.statusCode);
      }
    } catch (e) {
      return ApiResponse.failure(
        'Failed to parse response: $e',
        statusCode: response.statusCode,
      );
    }
  }

  /// Get detections from server (for future sync)
  Future<ApiResponse<List<Map<String, dynamic>>>> getDetections({
    DateTime? from,
    DateTime? to,
    int? limit,
    int? offset,
  }) async {
    final Map<String, String> params = {};
    if (from != null) params['from'] = from.toIso8601String();
    if (to != null) params['to'] = to.toIso8601String();
    if (limit != null) params['limit'] = limit.toString();
    if (offset != null) params['offset'] = offset.toString();

    final response = await _get('/detections', params: params);
    
    if (response.success && response.data != null) {
      final List<dynamic> items = response.data['items'] ?? response.data;
      return ApiResponse.success(
        items.cast<Map<String, dynamic>>(),
        statusCode: response.statusCode,
      );
    }
    
    return ApiResponse.failure(response.error ?? 'Failed to get detections');
  }

  /// Get heatmap data from server
  Future<ApiResponse<List<Map<String, dynamic>>>> getHeatmapData({
    DateTime? from,
    DateTime? to,
  }) async {
    final Map<String, String> params = {};
    if (from != null) params['from'] = from.toIso8601String();
    if (to != null) params['to'] = to.toIso8601String();

    final response = await _get('/heatmap', params: params);
    
    if (response.success && response.data != null) {
      final List<dynamic> items = response.data['hotspots'] ?? response.data;
      return ApiResponse.success(
        items.cast<Map<String, dynamic>>(),
        statusCode: response.statusCode,
      );
    }
    
    return ApiResponse.failure(response.error ?? 'Failed to get heatmap data');
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}
