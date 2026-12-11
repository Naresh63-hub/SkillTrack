import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skilltrack/core/config/supabase_config.dart';
import 'package:skilltrack/services/supabase_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Supabase Configuration & Auth Service Unit Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('SupabaseConfig has valid project URL and publishable key', () {
      expect(SupabaseConfig.url, isNotEmpty);
      expect(SupabaseConfig.url, contains('supabase.co'));
      expect(SupabaseConfig.anonKey, isNotEmpty);
      expect(SupabaseConfig.isConfigured, isTrue);
    });

    test(
        'SupabaseAuthService guest mode toggles correctly in SharedPreferences',
        () async {
      final authService = SupabaseAuthService.instance;

      expect(await authService.isGuestMode(), isFalse);

      await authService.setGuestMode(true);
      expect(await authService.isGuestMode(), isTrue);

      await authService.setGuestMode(false);
      expect(await authService.isGuestMode(), isFalse);
    });

    test(
        'SupabaseAuthService gracefully reports unauthenticated when client is uninitialized',
        () {
      final authService = SupabaseAuthService.instance;
      expect(authService.currentUser, isNull);
      expect(authService.currentSession, isNull);
      expect(authService.isAuthenticated, isFalse);
    });

    test(
        'SupabaseAuthService persists local login flag and clears it on signOut',
        () async {
      final authService = SupabaseAuthService.instance;

      expect(await authService.isLoggedInLocally(), isFalse);

      await authService.markLoggedInLocally(email: 'student@skilltrack.dev');
      expect(await authService.isLoggedInLocally(), isTrue);
      expect(await authService.isGuestMode(), isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('has_onboarded'), isTrue);
      expect(prefs.getString('last_signed_in_email'), 'student@skilltrack.dev');

      await authService.signOut();
      expect(await authService.isLoggedInLocally(), isFalse);
      expect(await authService.isGuestMode(), isFalse);
      expect(prefs.getString('last_signed_in_email'), isNull);
    });
  });
}
