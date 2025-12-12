/// Splash Screen - App initialization and loading
/// 
/// Handles initial setup, permission requests, and navigation
/// to the main app when ready.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/tflite_service.dart';
import '../services/camera_service.dart';
import '../services/db_service.dart';
import '../services/gps_service.dart';
import '../services/connectivity_service.dart';
import '../services/backend_service.dart';
import '../services/sync_service.dart';
import 'home_camera_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  
  String _statusMessage = 'Initializing...';
  double _progress = 0.0;
  bool _hasError = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
    
    _animationController.forward();
    
    // Start initialization after animation
    Future.delayed(const Duration(milliseconds: 500), _initialize);
  }

  Future<void> _initialize() async {
    try {
      // Step 1: Initialize Database
      _updateStatus('Setting up database...', 0.1);
      await Provider.of<DbService>(context, listen: false).initialize();
      
      // Step 2: Initialize Connectivity
      _updateStatus('Checking network...', 0.2);
      await Provider.of<ConnectivityService>(context, listen: false).initialize();
      
      // Step 3: Initialize Backend
      _updateStatus('Configuring backend...', 0.3);
      await Provider.of<BackendService>(context, listen: false).initialize();
      
      // Step 4: Initialize GPS
      _updateStatus('Setting up location...', 0.4);
      await Provider.of<GpsService>(context, listen: false).initialize();
      
      // Step 5: Initialize TFLite Model
      _updateStatus('Loading AI model...', 0.5);
      try {
        await Provider.of<TfliteService>(context, listen: false).initialize();
      } catch (e) {
        // Model might not be available yet - continue anyway
        debugPrint('TFLite init warning: $e');
        _updateStatus('AI model not found - detection disabled', 0.6);
        await Future.delayed(const Duration(seconds: 1));
      }
      
      // Step 6: Initialize Camera
      _updateStatus('Setting up camera...', 0.7);
      await Provider.of<CameraService>(context, listen: false).initialize();
      
      // Step 7: Initialize Sync Service
      _updateStatus('Configuring sync...', 0.9);
      await Provider.of<SyncService>(context, listen: false).initialize();
      
      // Complete
      _updateStatus('Ready!', 1.0);
      
      await Future.delayed(const Duration(milliseconds: 500));
      
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeCameraScreen()),
        );
      }
      
    } catch (e) {
      setState(() {
        _hasError = true;
        _errorMessage = e.toString();
        _statusMessage = 'Initialization failed';
      });
    }
  }

  void _updateStatus(String message, double progress) {
    if (mounted) {
      setState(() {
        _statusMessage = message;
        _progress = progress;
      });
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                
                // App Logo/Icon
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF4CAF50), Color(0xFF2E7D32)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF4CAF50).withOpacity(0.4),
                        blurRadius: 30,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.recycling,
                    size: 60,
                    color: Colors.white,
                  ),
                ),
                
                const SizedBox(height: 40),
                
                // App Name
                const Text(
                  'Mountain Trash',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Text(
                  'Monitor',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w300,
                    color: Color(0xFF4CAF50),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                Text(
                  'AI-powered trail cleanup assistant',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.7),
                  ),
                ),
                
                const Spacer(),
                
                // Progress Section
                if (_hasError)
                  _buildErrorSection()
                else
                  _buildProgressSection(),
                
                const SizedBox(height: 40),
                
                // Version
                Text(
                  'v1.0.0',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withOpacity(0.3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgressSection() {
    return Column(
      children: [
        SizedBox(
          width: 200,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: _progress,
              backgroundColor: Colors.white.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF4CAF50)),
              minHeight: 6,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _statusMessage,
          style: TextStyle(
            fontSize: 14,
            color: Colors.white.withOpacity(0.7),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorSection() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 40),
              const SizedBox(height: 12),
              const Text(
                'Initialization Failed',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ?? 'Unknown error',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: () {
            setState(() {
              _hasError = false;
              _errorMessage = null;
              _progress = 0;
            });
            _initialize();
          },
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF4CAF50),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
          ),
        ),
      ],
    );
  }
}
