// Auth API for Memorize (Flutter), ported from the web auth branch
// (AliZok/Memorize, branch `auth`: src/api/auth.js).
//
// Supabase Auth email/password for learners. Learning stays open
// without login; admin/role work is web-only and not in this app.
// Uses the anon key only (see SupabaseService.apiKey).
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  static User? get currentUser => _client.auth.currentUser;
  static Session? get currentSession => _client.auth.currentSession;

  static Stream<AuthState> get authStateChanges =>
      _client.auth.onAuthStateChange;

  static Future<AuthResponse> signUp(String email, String password) async {
    final res = await _client.auth.signUp(email: email, password: password);
    return res;
  }

  static Future<AuthResponse> signIn(String email, String password) async {
    final res = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    return res;
  }

  /// Google (Gmail) sign-in via Supabase Auth OAuth. Opens the system
  /// browser; Google/Supabase redirect back into the app through the
  /// deep link below (Android intent-filter + iOS URL scheme), and
  /// supabase_flutter turns that into a session, which arrives on
  /// [authStateChanges]. Requires the Google provider enabled in the
  /// Supabase dashboard and this redirect URL in its allow list.
  static const googleRedirectUrl = 'io.supabase.memorize://login-callback/';

  static Future<bool> signInWithGoogle() {
    return _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: googleRedirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  /// Own profile row (role + member-since), mirroring web getMyProfile.
  static Future<Map<String, dynamic>?> getMyProfile() async {
    final user = currentUser;
    if (user == null) return null;
    return _client
        .from('profiles')
        .select('id, email, role, created_at')
        .eq('id', user.id)
        .single();
  }

  static Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
