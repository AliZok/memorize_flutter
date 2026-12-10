// Auth state for the app, mirroring the web auth branch
// (AliZok/Memorize, branch `auth`: App.vue loads session + role into
// $store on start and subscribes to auth changes).
//
// Learning stays open without login (like the web); only content
// management is gated behind [canManage] (admin or boss). The role is
// the REAL role from the database — no preview override here.
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  User? _user;
  String? _role;
  bool _authReady = false;

  User? get user => _user;
  String? get role => _role;
  bool get authReady => _authReady;
  bool get isLoggedIn => _user != null;
  bool get isBoss => _role == 'boss';
  bool get isAdmin => _role == 'admin';

  /// Content management (upload / edit / delete) is for admin and boss.
  /// Clients learn only.
  bool get canManage => _role == 'boss' || _role == 'admin';

  AuthProvider() {
    _init();
  }

  Future<void> _init() async {
    _user = AuthService.currentUser;
    if (_user != null) {
      await _loadRole();
    }
    AuthService.authStateChanges.listen((data) async {
      _user = data.session?.user;
      if (_user == null) {
        _role = null;
      } else {
        await _loadRole();
      }
      _authReady = true;
      notifyListeners();
    });
    _authReady = true;
    notifyListeners();
  }

  Future<void> _loadRole() async {
    try {
      _role = await AuthService.getMyRole();
    } catch (_) {
      _role = null;
    }
  }

  Future<void> refreshRole() async {
    await _loadRole();
    notifyListeners();
  }

  Future<void> signOut() async {
    await AuthService.signOut();
    _user = null;
    _role = null;
    notifyListeners();
  }
}
