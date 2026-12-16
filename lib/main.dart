import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'core/config/supabase_config.dart';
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

  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWebNoWebWorker;
  }

  // Parallel initialization with a safe non-throwing timeout so persisted sessions restore cleanly
  Widget? fastHome;
  try {
    Future<void> initSupabaseSafe() async {
      if (!SupabaseConfig.isConfigured) return;
      try {
        await Supabase.initialize(
          url: SupabaseConfig.url,
          anonKey: SupabaseConfig.anonKey,
        ).timeout(const Duration(milliseconds: 1800));
      } catch (e) {
        debugPrint('Supabase initialization notice: $e');
      }
    }

    final results = await Future.wait([
      initSupabaseSafe(),
      NotificationService.instance.init().then((_) {
        NotificationService.instance.requestPermissions().catchError((_) => false);
      }).catchError((_) {}),
      SharedPreferences.getInstance(),
      ProfileRepository()
          .getProfile()
          .catchError((_) => StudentProfile(name: '')),
      RecurringTaskRepository()
          .generatePendingTasks()
          .catchError((_) => 0),
      TaskReminderService()
          .processTriggeredReminders()
          .catchError((_) {}),
    ]);

    final prefs = results[2] as SharedPreferences;
    final profile = results[3] as StudentProfile;

    // Check if app was launched via public student portfolio URL (e.g. /#/p/username or /p/username)
    final publicHandle = SkillTrackApp.extractPublicHandle(Uri.base);
    if (publicHandle != null && publicHandle.isNotEmpty) {
      fastHome = PublicPortfolioScreen(handle: publicHandle);
    } else {
      final hasOnboarded = prefs.getBool('has_onboarded') ?? false;
      final hasValidProfile = profile.name.trim().isNotEmpty;
      final isGuest = prefs.getBool('is_guest_mode') ?? false;
      final isAuth = SupabaseAuthService.instance.isAuthenticated;
      final hasLocalFlag = prefs.containsKey('is_logged_in_locally');
      final isLoggedInLocally = prefs.getBool('is_logged_in_locally') ?? false;

      if (isAuth) {
        await SupabaseAuthService.instance.markLoggedInLocally(
          email: SupabaseAuthService.instance.currentUser?.email,
        );
      }

      // Preserve existing users who already set up a profile prior to the local flag,
      // while strictly respecting explicit sign-out (where is_logged_in_locally == false).
      final hasActiveSession = isAuth ||
          isGuest ||
          isLoggedInLocally ||
          (!hasLocalFlag && hasOnboarded && hasValidProfile);

      if (hasValidProfile && hasActiveSession) {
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

  CloudSyncService.instance.initialize();

  runApp(SkillTrackApp(initialHome: fastHome));
}
