import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';

class SupabaseAuthService {
  static final SupabaseAuthService instance = SupabaseAuthService._internal();
  SupabaseAuthService._internal();

  static const String _guestModeKey = 'is_guest_mode';
  static const String _loggedInKey = 'is_logged_in_locally';
  static const String _onboardedKey = 'has_onboarded';
  static const String _userEmailKey = 'last_signed_in_email';
  static Future<void>? _initFuture;

  /// Initializes Supabase once in a single-flight, non-throwing future with a
  /// bounded timeout so startup and offline launches never stall.
  Future<void> ensureInitialized({
    Duration timeout = const Duration(milliseconds: 1800),
  }) {
    if (isReady || !SupabaseConfig.isConfigured) {
      return Future.value();
    }
    _initFuture ??= () async {
      try {
        await Supabase.initialize(
          url: SupabaseConfig.url,
          anonKey: SupabaseConfig.anonKey,
        ).timeout(timeout);
      } catch (e) {
        debugPrint('Supabase initialization notice: $e');
        _initFuture = null;
      }
    }();
    return _initFuture!;
  }

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Whether Supabase has been initialized successfully
  bool get isReady => _client != null;

  /// Currently authenticated user
  User? get currentUser => _client?.auth.currentUser;

  /// Currently active session
  Session? get currentSession => _client?.auth.currentSession;

  /// Returns true if a valid user session is active
  bool get isAuthenticated => currentUser != null;

  /// Stream of Supabase authentication state changes
  Stream<AuthState>? get onAuthStateChange => _client?.auth.onAuthStateChange;

  /// Checks if student chose to use the app in Guest / Offline mode
  Future<bool> isGuestMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_guestModeKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Checks whether the user previously signed in and has not signed out
  Future<bool> isLoggedInLocally() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_loggedInKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persists local authenticated session state so offline restarts or slow
  /// session refreshes do not bounce an active user back to the login screen.
  Future<void> markLoggedInLocally({String? email}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_loggedInKey, true);
      await prefs.setBool(_guestModeKey, false);
      await prefs.setBool(_onboardedKey, true);
      if (email != null && email.trim().isNotEmpty) {
        await prefs.setString(_userEmailKey, email.trim());
      }
    } catch (_) {}
  }

  /// Sets or clears guest mode status
  Future<void> setGuestMode(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_guestModeKey, enabled);
      if (enabled) {
        await prefs.setBool(_onboardedKey, true);
      }
    } catch (_) {}
  }

  /// Signs up a new student with email and password
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final client = _client;
    if (client == null) {
      throw const AuthException('Supabase client is not initialized.');
    }

    final response = await client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: _getAuthRedirectUrl(),
      data: fullName != null && fullName.trim().isNotEmpty
          ? {'full_name': fullName.trim()}
          : null,
    );

    if (response.session != null) {
      await markLoggedInLocally(email: response.user?.email ?? email);
    } else {
      await setGuestMode(false);
    }
    return response;
  }

  /// Signs in an existing student with email and password
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      throw const AuthException('Supabase client is not initialized.');
    }

    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );

    await markLoggedInLocally(email: response.user?.email ?? email);
    return response;
  }

  /// Helper to get the canonical OAuth / auth redirect URL
  String _getAuthRedirectUrl() {
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.isNotEmpty && !origin.contains('localhost')) {
        return origin;
      }
      return 'https://skill-track-ashy.vercel.app';
    }
    return 'io.supabase.skilltrack://login-callback/';
  }

  /// Signs in with Google OAuth provider
  Future<bool> signInWithGoogle() async {
    final client = _client;
    if (client == null) {
      throw const AuthException('Supabase client is not initialized.');
    }

    return await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: _getAuthRedirectUrl(),
    );
  }

  /// Sends a password reset email
  Future<void> resetPassword(String email) async {
    final client = _client;
    if (client == null) {
      throw const AuthException('Supabase client is not initialized.');
    }

    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: _getAuthRedirectUrl(),
    );
  }

  /// Signs out the current user and clears session
  Future<void> signOut() async {
    try {
      await _client?.auth.signOut();
    } catch (e) {
      debugPrint('Supabase sign out notice: $e');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_loggedInKey, false);
      await prefs.setBool(_guestModeKey, false);
      await prefs.remove(_userEmailKey);
    } catch (_) {}
  }
}
