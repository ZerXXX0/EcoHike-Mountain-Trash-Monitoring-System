/// Mountain Trash Monitor - Main Entry Point
/// 
/// Offline-first mobile app for detecting trash on mountain trails
/// using YOLOv12 TFLite inference with GPS location tracking.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'screens/splash_screen.dart';
import 'screens/home_camera_screen.dart';
import 'screens/history_screen.dart';
import 'screens/detection_detail_screen.dart';
import 'screens/settings_screen.dart';
import 'services/tflite_service.dart';
import 'services/camera_service.dart';
import 'services/detection_service.dart';
import 'services/db_service.dart';
import 'services/gps_service.dart';
import 'services/connectivity_service.dart';
import 'services/backend_service.dart';
import 'services/sync_service.dart';
import 'models/detection_model.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF1A1A2E),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  
  runApp(const MountainTrashMonitorApp());
}

/// Main application widget with all providers
class MountainTrashMonitorApp extends StatelessWidget {
  const MountainTrashMonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Database service - must be first as others depend on it
        ChangeNotifierProvider(
          create: (_) => DbService(),
        ),
        
        // TFLite inference service
        ChangeNotifierProvider(
          create: (_) => TfliteService(),
        ),
        
        // Camera service
        ChangeNotifierProvider(
          create: (_) => CameraService(),
        ),
        
        // GPS location service
        ChangeNotifierProvider(
          create: (_) => GpsService(),
        ),
        
        // Connectivity monitoring
        ChangeNotifierProvider(
          create: (_) => ConnectivityService(),
        ),
        
        // Backend API service
        ChangeNotifierProvider(
          create: (_) => BackendService(),
        ),
        
        // Detection service - depends on camera, tflite, db, gps
        ChangeNotifierProxyProvider4<CameraService, TfliteService, DbService, GpsService, DetectionService>(
          create: (context) => DetectionService(
            cameraService: context.read<CameraService>(),
            tfliteService: context.read<TfliteService>(),
            dbService: context.read<DbService>(),
            gpsService: context.read<GpsService>(),
          ),
          update: (context, camera, tflite, db, gps, previous) =>
              previous ?? DetectionService(
                cameraService: camera,
                tfliteService: tflite,
                dbService: db,
                gpsService: gps,
              ),
        ),
        
        // Sync service - depends on db, backend, connectivity
        ChangeNotifierProxyProvider3<DbService, BackendService, ConnectivityService, SyncService>(
          create: (context) => SyncService(
            dbService: context.read<DbService>(),
            backendService: context.read<BackendService>(),
            connectivityService: context.read<ConnectivityService>(),
          ),
          update: (context, db, backend, connectivity, previous) =>
              previous ?? SyncService(
                dbService: db,
                backendService: backend,
                connectivityService: connectivity,
              ),
        ),
      ],
      child: MaterialApp(
        title: 'Mountain Trash Monitor',
        debugShowCheckedModeBanner: false,
        
        // Theme configuration
        theme: _buildLightTheme(),
        darkTheme: _buildDarkTheme(),
        themeMode: ThemeMode.system,
        
        // Routes
        initialRoute: '/',
        routes: {
          '/': (context) => const SplashScreen(),
          '/home': (context) => const HomeCameraScreen(),
          '/history': (context) => const HistoryScreen(),
          '/settings': (context) => const SettingsScreen(),
        },
        
        // Dynamic route for detection detail
        onGenerateRoute: (settings) {
          if (settings.name == '/detail') {
            final record = settings.arguments as DetectionRecord;
            return MaterialPageRoute(
              builder: (context) => DetectionDetailScreen(record: record),
            );
          }
          return null;
        },
      ),
    );
  }

  ThemeData _buildLightTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF4CAF50),
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: Color(0xFF4CAF50),
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardTheme(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Color(0xFF4CAF50),
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        filled: true,
        fillColor: Colors.grey[50],
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF4CAF50),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF1A1A2E),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: Color(0xFF1A1A2E),
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardTheme(
        elevation: 2,
        color: const Color(0xFF252542),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Color(0xFF4CAF50),
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        filled: true,
        fillColor: const Color(0xFF252542),
      ),
    );
  }
}
