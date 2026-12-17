import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'app.dart';
import 'core/notifications/notification_service.dart';
import 'features/portfolio/screens/public_portfolio_screen.dart';
import 'models/student_profile.dart';
import 'repositories/profile_repository.dart';
import 'repositories/recurring_task_repository.dart';
import 'services/cloud_sync_service.dart';
import 'services/supabase_auth_service.dart';
import 'services/task_reminder_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWebNoWebWorker;
  }

  // Fast-path launch using SharedPreferences so UI mounts within milliseconds
  // instead of blocking on SQLite schema checks, timezone decompression, or network.
  Widget? fastHome;
  try {
    final publicHandle = SkillTrackApp.extractPublicHandle(Uri.base);
    if (publicHandle != null && publicHandle.isNotEmpty) {
      await SupabaseAuthService.instance.ensureInitialized();
      fastHome = PublicPortfolioScreen(handle: publicHandle);
    } else {
      final prefs = await SharedPreferences.getInstance();
      final hasOnboarded = prefs.getBool('has_onboarded') ?? false;
      final isGuest = prefs.getBool('is_guest_mode') ?? false;
      final hasLocalFlag = prefs.containsKey('is_logged_in_locally');
      final isLoggedInLocally = prefs.getBool('is_logged_in_locally') ?? false;

      final hasLocalSession =
          isGuest || isLoggedInLocally || (!hasLocalFlag && hasOnboarded);

      bool? hasValidProfile = prefs.getBool('has_valid_profile');
      if (hasValidProfile == null && hasLocalSession) {
        // One-time migration lookup for users updating from an earlier build.
        final profile = await ProfileRepository()
            .getProfile()
            .catchError((_) => StudentProfile(name: ''));
        hasValidProfile = profile.name.trim().isNotEmpty;
      }

      if (hasValidProfile == true && hasLocalSession) {
        final savedTab = prefs.getInt('last_active_tab_index') ?? 0;
        final savedRoute = prefs.getString('last_active_route');
        fastHome = MainNavigationShell(
          initialIndex: savedTab,
          initialRoute: savedRoute,
        );
      }
    }
  } catch (e) {
    debugPrint('Startup fast-resume notice: $e');
  }

  runApp(SkillTrackApp(initialHome: fastHome));

  // Run non-UI-blocking services after the first frame is painted.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initializeBackgroundServices());
  });
}

Future<void> _initializeBackgroundServices() async {
  unawaited(
    SupabaseAuthService.instance.ensureInitialized().then((_) {
      CloudSyncService.instance.initialize();
    }),
  );

  // Let Dashboard & first frame settle before timezone DB parsing and maintenance work.
  await Future<void>.delayed(const Duration(milliseconds: 350));

  unawaited(
    NotificationService.instance.init().then((_) async {
      await NotificationService.instance
          .requestPermissions()
          .catchError((_) => false);
      await TaskReminderService()
          .rescheduleAllPendingReminders()
          .catchError((_) {});
      TaskReminderService().startRealtimeMonitor();
    }).catchError((_) {}),
  );

  unawaited(
    RecurringTaskRepository().generatePendingTasks().catchError((_) => 0),
  );
}
