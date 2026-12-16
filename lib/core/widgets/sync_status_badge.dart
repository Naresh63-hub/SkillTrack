import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../../services/cloud_sync_service.dart';
import '../../services/supabase_auth_service.dart';
import '../../services/sync_event_bus.dart';

/// Compact live sync indicator showing real-time Web <-> Mobile cloud status.
/// Tapping triggers an immediate two-way sync.
class SyncStatusBadge extends StatelessWidget {
  final bool compact;

  const SyncStatusBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatusInfo>(
      valueListenable: SyncEventBus.instance.statusNotifier,
      builder: (context, info, _) {
        final isAuth = SupabaseAuthService.instance.isAuthenticated;

        Color bgColor;
        Color fgColor;
        String label;
        IconData icon;

        if (!isAuth) {
          bgColor = AppColors.secondaryCard;
          fgColor = AppColors.mutedText;
          label = compact ? 'Local' : 'Local Only';
          icon = Icons.cloud_off_rounded;
        } else {
          switch (info.state) {
            case SyncConnectionState.syncing:
              bgColor = const Color(0xFFEDE9FE);
              fgColor = AppColors.primaryPurple;
              label = 'Syncing...';
              icon = Icons.sync_rounded;
              break;
            case SyncConnectionState.error:
              bgColor = const Color(0xFFFEF3C7);
              fgColor = const Color(0xFFB45309);
              label = info.pendingCount > 0
                  ? 'Pending (${info.pendingCount})'
                  : 'Retry Sync';
              icon = Icons.cloud_sync_rounded;
              break;
            case SyncConnectionState.offline:
              bgColor = const Color(0xFFFEF3C7);
              fgColor = const Color(0xFFB45309);
              label = 'Offline';
              icon = Icons.cloud_off_rounded;
              break;
            case SyncConnectionState.synced:
            case SyncConnectionState.idle:
              bgColor = const Color(0xFFECFDF5);
              fgColor = const Color(0xFF047857);
              label = info.pendingCount > 0
                  ? 'Pending (${info.pendingCount})'
                  : (info.realtimeConnected
                      ? (compact ? 'Live' : 'Live Sync')
                      : 'Synced');
              icon = Icons.cloud_done_rounded;
              break;
          }
        }

        return InkWell(
          onTap: () {
            if (!isAuth) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      'Sign in via Settings to enable live Web & Mobile sync.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
              return;
            }
            CloudSyncService.instance.syncAll(forceBackfill: true);
          },
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 8 : 10,
              vertical: 4.5,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: fgColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (info.state == SyncConnectionState.syncing && isAuth)
                  SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      valueColor: AlwaysStoppedAnimation<Color>(fgColor),
                    ),
                  )
                else
                  Icon(icon, size: 13, color: fgColor),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
