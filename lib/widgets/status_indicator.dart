/// Status Indicator - Visual indicators for app state
/// 
/// Shows connection status, sync status, GPS status, and
/// inference performance metrics.

import 'package:flutter/material.dart';
import '../services/connectivity_service.dart';
import '../services/sync_service.dart';
import '../services/gps_service.dart';

/// Connection status indicator
class ConnectionStatusIndicator extends StatelessWidget {
  final ConnectivityStatus status;
  final String? label;
  final bool compact;

  const ConnectionStatusIndicator({
    super.key,
    required this.status,
    this.label,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String text) = switch (status) {
      ConnectivityStatus.online => (Icons.wifi, Colors.green, 'Online'),
      ConnectivityStatus.offline => (Icons.wifi_off, Colors.red, 'Offline'),
      ConnectivityStatus.unknown => (Icons.wifi_find, Colors.grey, 'Unknown'),
    };

    if (compact) {
      return Tooltip(
        message: label ?? text,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label ?? text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sync status indicator
class SyncStatusIndicator extends StatelessWidget {
  final SyncState state;
  final int pendingCount;
  final VoidCallback? onTap;
  final bool compact;

  const SyncStatusIndicator({
    super.key,
    required this.state,
    required this.pendingCount,
    this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String text) = switch (state) {
      SyncState.idle when pendingCount == 0 => (Icons.cloud_done, Colors.green, 'Synced'),
      SyncState.idle => (Icons.cloud_upload, Colors.orange, '$pendingCount pending'),
      SyncState.syncing => (Icons.sync, Colors.blue, 'Syncing...'),
      SyncState.paused => (Icons.pause, Colors.grey, 'Paused'),
      SyncState.error => (Icons.error_outline, Colors.red, 'Sync Error'),
    };

    final Widget indicator = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(compact ? 8 : 20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          state == SyncState.syncing
              ? SizedBox(
                  width: compact ? 14 : 16,
                  height: compact ? 14 : 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                )
              : Icon(icon, size: compact ? 14 : 16, color: color),
          if (!compact) ...[
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: indicator,
      );
    }

    return indicator;
  }
}

/// GPS status indicator
class GpsStatusIndicator extends StatelessWidget {
  final GpsPermissionStatus permissionStatus;
  final bool hasLocation;
  final double? accuracy;
  final VoidCallback? onTap;
  final bool compact;

  const GpsStatusIndicator({
    super.key,
    required this.permissionStatus,
    required this.hasLocation,
    this.accuracy,
    this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String text) = _getStatusInfo();

    final Widget indicator = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(compact ? 8 : 20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 14 : 16, color: color),
          if (!compact) ...[
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: indicator,
      );
    }

    return indicator;
  }

  (IconData, Color, String) _getStatusInfo() {
    if (permissionStatus == GpsPermissionStatus.denied ||
        permissionStatus == GpsPermissionStatus.deniedForever) {
      return (Icons.location_off, Colors.red, 'GPS Denied');
    }
    
    if (permissionStatus == GpsPermissionStatus.disabled) {
      return (Icons.location_disabled, Colors.orange, 'GPS Disabled');
    }
    
    if (!hasLocation) {
      return (Icons.location_searching, Colors.orange, 'Searching...');
    }
    
    if (accuracy != null && accuracy! < 20) {
      return (Icons.location_on, Colors.green, 'GPS (${accuracy!.toStringAsFixed(0)}m)');
    }
    
    if (accuracy != null && accuracy! < 50) {
      return (Icons.location_on, Colors.orange, 'GPS (${accuracy!.toStringAsFixed(0)}m)');
    }
    
    return (Icons.location_on, Colors.yellow, 'GPS (weak)');
  }
}

/// Inference performance indicator
class InferenceIndicator extends StatelessWidget {
  final double fps;
  final double inferenceTime;
  final bool compact;

  const InferenceIndicator({
    super.key,
    required this.fps,
    required this.inferenceTime,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = fps >= 15
        ? Colors.green
        : fps >= 10
            ? Colors.orange
            : Colors.red;

    if (compact) {
      return Tooltip(
        message: '${fps.toStringAsFixed(1)} FPS (${inferenceTime.toStringAsFixed(0)}ms)',
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${fps.toStringAsFixed(0)}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.speed, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            '${fps.toStringAsFixed(1)} FPS',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${inferenceTime.toStringAsFixed(0)}ms',
            style: TextStyle(
              color: color.withOpacity(0.7),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Detection count indicator
class DetectionCountIndicator extends StatelessWidget {
  final int count;
  final bool compact;

  const DetectionCountIndicator({
    super.key,
    required this.count,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = count > 0 ? Colors.blue : Colors.grey;

    if (compact) {
      return Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$count',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.center_focus_strong, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            '$count detection${count != 1 ? 's' : ''}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Combined status bar
class StatusBar extends StatelessWidget {
  final ConnectivityStatus connectivity;
  final SyncState syncState;
  final int pendingSync;
  final GpsPermissionStatus gpsPermission;
  final bool hasGpsLocation;
  final double? gpsAccuracy;
  final double? fps;
  final double? inferenceTime;
  final VoidCallback? onSyncTap;
  final VoidCallback? onGpsTap;

  const StatusBar({
    super.key,
    required this.connectivity,
    required this.syncState,
    required this.pendingSync,
    required this.gpsPermission,
    required this.hasGpsLocation,
    this.gpsAccuracy,
    this.fps,
    this.inferenceTime,
    this.onSyncTap,
    this.onGpsTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ConnectionStatusIndicator(
              status: connectivity,
              compact: true,
            ),
            const SizedBox(width: 6),
            SyncStatusIndicator(
              state: syncState,
              pendingCount: pendingSync,
              onTap: onSyncTap,
              compact: true,
            ),
            const SizedBox(width: 6),
            GpsStatusIndicator(
              permissionStatus: gpsPermission,
              hasLocation: hasGpsLocation,
              accuracy: gpsAccuracy,
              onTap: onGpsTap,
              compact: true,
            ),
            if (fps != null && inferenceTime != null) ...[
              const SizedBox(width: 6),
              InferenceIndicator(
                fps: fps!,
                inferenceTime: inferenceTime!,
                compact: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
