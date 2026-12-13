// Learner auth state. Learning stays open without login (like the
// web); login only personalizes the app. Admin work (roles, user
// management, content editing) is web-only and does not exist here.
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  User? _user;
  bool _authReady = false;

  User? get user => _user;
  bool get authReady => _authReady;
  bool get isLoggedIn => _user != null;

  AuthProvider() {
    _init();
  }

  void _init() {
    _user = AuthService.currentUser;
    AuthService.authStateChanges.listen((data) {
      _user = data.session?.user;
      _authReady = true;
      notifyListeners();
    });
    _authReady = true;
    notifyListeners();
  }

  Future<void> signOut() async {
    await AuthService.signOut();
    _user = null;
    notifyListeners();
  }
}
