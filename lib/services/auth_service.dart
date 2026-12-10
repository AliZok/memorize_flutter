// Auth API for Memorize (Flutter), ported from the web auth branch
// (AliZok/Memorize, branch `auth`: src/api/auth.js).
//
// Supabase Auth email/password + the `profiles` table (id uuid ->
// auth.users, email, role boss/admin/client, default client). The profile
// row is created server-side by a database trigger on sign-up, never
// from the client. Role changes are enforced by RLS (only boss).
//
// IMPORTANT: this only works correctly with the anon key (see
// SupabaseService.apiKey). The old service_role key bypassed RLS, which
// would have made every role check meaningless.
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

  static Future<void> signOut() async {
    await _client.auth.signOut();
  }

  /// Own profile row (id, email, role, created_at) or null when logged out.
  static Future<Map<String, dynamic>?> getMyProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final data = await _client
        .from('profiles')
        .select('id, email, role, created_at')
        .eq('id', user.id)
        .maybeSingle();
    return data;
  }

  static Future<String?> getMyRole() async {
    try {
      final profile = await getMyProfile();
      return profile?['role'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Boss only (enforced by RLS): list every profile.
  static Future<List<Map<String, dynamic>>> listProfiles() async {
    final data = await _client
        .from('profiles')
        .select('id, email, role, created_at')
        .order('created_at', ascending: true);
    return List<Map<String, dynamic>>.from(data);
  }

  /// Boss only (enforced by RLS): change someone's role.
  static Future<void> setUserRole(String userId, String role) async {
    await _client.from('profiles').update({'role': role}).eq('id', userId);
  }
}
