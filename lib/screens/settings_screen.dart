/// Settings Screen - App configuration and info
/// 
/// Configure backend URL, API key, view storage usage,
/// trigger manual sync, and view model info.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/backend_service.dart';
import '../services/sync_service.dart';
import '../services/db_service.dart';
import '../services/tflite_service.dart';
import '../services/gps_service.dart';
import '../utils/image_utils.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _baseUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  
  int _imageStorageSize = 0;
  int _detectionCount = 0;
  int _unsyncedCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadStats();
  }

  Future<void> _loadSettings() async {
    final backendService = Provider.of<BackendService>(context, listen: false);
    _baseUrlController.text = BackendConfig.baseUrl;
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    
    try {
      final dbService = Provider.of<DbService>(context, listen: false);
      final syncService = Provider.of<SyncService>(context, listen: false);
      
      final imageSize = await ImageUtils.getImagesStorageSize();
      final count = await dbService.getDetectionCount();
      
      setState(() {
        _imageStorageSize = imageSize;
        _detectionCount = count;
        _unsyncedCount = syncService.pendingCount;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    final backendService = Provider.of<BackendService>(context, listen: false);
    
    await backendService.setBaseUrl(_baseUrlController.text.trim());
    
    if (_apiKeyController.text.isNotEmpty) {
      await backendService.setApiKey(_apiKeyController.text.trim());
    }
    
    _showSnackBar('Settings saved');
  }

  Future<void> _testConnection() async {
    final backendService = Provider.of<BackendService>(context, listen: false);
    
    _showSnackBar('Testing connection...');
    
    final result = await backendService.testConnection();
    
    if (result.success) {
      _showSnackBar('Connection successful!', isSuccess: true);
    } else {
      _showSnackBar('Connection failed: ${result.error}', isError: true);
    }
  }

  Future<void> _triggerSync() async {
    final syncService = Provider.of<SyncService>(context, listen: false);
    
    if (syncService.pendingCount == 0) {
      _showSnackBar('Nothing to sync');
      return;
    }
    
    _showSnackBar('Starting sync...');
    await syncService.syncNow();
    _loadStats();
  }

  Future<void> _clearAllData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All Data'),
        content: const Text(
          'This will delete all detection records and images. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final dbService = Provider.of<DbService>(context, listen: false);
      await dbService.clearAllData();
      _loadStats();
      _showSnackBar('All data cleared');
    }
  }

  void _showSnackBar(String message, {bool isError = false, bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? Colors.red
            : isSuccess
                ? Colors.green
                : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: const Color(0xFF1A1A2E),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Server Configuration
            _buildSection(
              'Server Configuration',
              Icons.cloud,
              [
                _buildTextField(
                  controller: _baseUrlController,
                  label: 'Backend URL',
                  hint: 'http://localhost:8000',
                  icon: Icons.link,
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _apiKeyController,
                  label: 'API Key',
                  hint: 'Enter your API key',
                  icon: Icons.key,
                  obscure: true,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _testConnection,
                        icon: const Icon(Icons.wifi_find),
                        label: const Text('Test'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _saveSettings,
                        icon: const Icon(Icons.save),
                        label: const Text('Save'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4CAF50),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Sync Status
            _buildSection(
              'Sync Status',
              Icons.sync,
              [
                Consumer<SyncService>(
                  builder: (context, syncService, _) {
                    return Column(
                      children: [
                        _buildStatRow(
                          'Pending Uploads',
                          '${syncService.pendingCount}',
                          color: syncService.pendingCount > 0
                              ? Colors.orange
                              : Colors.green,
                        ),
                        _buildStatRow(
                          'Last Sync',
                          syncService.lastSyncTime != null
                              ? _formatDateTime(syncService.lastSyncTime!)
                              : 'Never',
                        ),
                        _buildStatRow(
                          'Status',
                          syncService.state.name.toUpperCase(),
                          color: syncService.state == SyncState.error
                              ? Colors.red
                              : null,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: syncService.isSyncing ? null : _triggerSync,
                            icon: syncService.isSyncing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.cloud_upload),
                            label: Text(
                              syncService.isSyncing
                                  ? 'Syncing...'
                                  : 'Sync Now',
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2196F3),
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Storage Stats
            _buildSection(
              'Storage',
              Icons.storage,
              [
                if (_isLoading)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  _buildStatRow(
                    'Total Detections',
                    '$_detectionCount',
                  ),
                  _buildStatRow(
                    'Unsynced',
                    '$_unsyncedCount',
                    color: _unsyncedCount > 0 ? Colors.orange : null,
                  ),
                  _buildStatRow(
                    'Image Storage',
                    ImageUtils.formatBytes(_imageStorageSize),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _clearAllData,
                      icon: const Icon(Icons.delete_forever),
                      label: const Text('Clear All Data'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Model Info
            _buildSection(
              'AI Model',
              Icons.memory,
              [
                Consumer<TfliteService>(
                  builder: (context, tflite, _) {
                    final info = tflite.getModelInfo();
                    return Column(
                      children: [
                        _buildStatRow(
                          'Status',
                          tflite.isInitialized ? 'Loaded' : 'Not Loaded',
                          color: tflite.isInitialized ? Colors.green : Colors.red,
                        ),
                        _buildStatRow(
                          'Model Path',
                          info['modelPath'] ?? 'N/A',
                        ),
                        _buildStatRow(
                          'Input Size',
                          '${info['inputSize'] ?? 'N/A'}x${info['inputSize'] ?? 'N/A'}',
                        ),
                        _buildStatRow(
                          'Classes',
                          '${info['numClasses'] ?? 'N/A'}',
                        ),
                        if (info['inputShape'] != null)
                          _buildStatRow(
                            'Input Shape',
                            info['inputShape'].toString(),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // GPS Status
            _buildSection(
              'Location',
              Icons.location_on,
              [
                Consumer<GpsService>(
                  builder: (context, gps, _) {
                    return Column(
                      children: [
                        _buildStatRow(
                          'Permission',
                          gps.permissionStatus.name,
                          color: gps.isLocationAvailable ? Colors.green : Colors.red,
                        ),
                        if (gps.lastLocation != null) ...[
                          _buildStatRow(
                            'Last Location',
                            '${gps.lastLocation!.latitude.toStringAsFixed(4)}, ${gps.lastLocation!.longitude.toStringAsFixed(4)}',
                          ),
                          _buildStatRow(
                            'Accuracy',
                            '${gps.lastLocation!.accuracy?.toStringAsFixed(0) ?? 'N/A'}m',
                          ),
                        ],
                        if (!gps.isLocationAvailable)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  if (gps.permissionStatus == GpsPermissionStatus.deniedForever) {
                                    await gps.openSettings();
                                  } else if (gps.permissionStatus == GpsPermissionStatus.disabled) {
                                    await gps.openLocationSettings();
                                  } else {
                                    await gps.requestPermission();
                                  }
                                },
                                icon: const Icon(Icons.settings),
                                label: const Text('Enable Location'),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // About
            _buildSection(
              'About',
              Icons.info,
              [
                _buildStatRow('App Version', '1.0.0'),
                _buildStatRow('Build', '2024.12.12'),
                const SizedBox(height: 8),
                const Text(
                  'Mountain Trash Monitor helps you detect and track trash on mountain trails using AI-powered detection.',
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF4CAF50), size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    IconData? icon,
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon != null ? Icon(icon) : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey[600]),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}
