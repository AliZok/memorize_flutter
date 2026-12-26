import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'landing_screen.dart';
import 'login_screen.dart';
import 'player_screen.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';

/// Bottom-toolbar navigation from the login/register screens
/// (Ali, 26 Dec 2026): the toolbar is visible there too, so
/// its buttons must reach the same destinations as everywhere
/// else. Home/phrases/playlists reset the stack to that page;
/// quiz/profile push on top and come back through this same
/// handler. Logged out, slot 4 is Login, not Profile.
void handleAuthBottomNavTap(
  BuildContext context,
  int index, {
  bool fromRegister = false,
}) {
  final auth = context.read<AuthProvider>();
  switch (index) {
    case 0:
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LandingScreen()),
        (_) => false,
      );
    case 1:
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const PlayerScreen(openCategories: true),
        ),
        (_) => false,
      );
    case 2:
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const PlayerScreen(openPlaylists: true),
        ),
        (_) => false,
      );
    case 3:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => QuizScreen(
            onNavigate: (i) {
              // Quiz already popped itself; slot 4 logged out
              // lands back on the login screen underneath.
              handleAuthBottomNavTap(context, i, fromRegister: fromRegister);
            },
          ),
        ),
      );
    case 4:
      if (!auth.isLoggedIn) {
        // Already on login; from register, go to login.
        if (fromRegister) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          );
        }
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProfileScreen(
            onNavigate: (i) =>
                handleAuthBottomNavTap(context, i, fromRegister: fromRegister),
          ),
        ),
      );
  }
}
