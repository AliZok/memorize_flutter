import 'package:flutter/material.dart';

import '../services/language_service.dart';
import '../theme/app_colors.dart';
import 'fa_text.dart';

/// Canonical mobile bottom navigation (Ali, 24 Dec 2026): the
/// frequent destinations that used to sit in the top corners
/// (categories menu, playlist dropdown, quiz/profile inside the
/// controls dropdown) relocated into one thumb-zone bar, matching
/// the web mobile view. Same handlers as before — this bar only
/// moves where they are tapped. 64dp tall plus the safe-area
/// five equal slots, icon + 11sp label, >=48dp targets.
class MobileBottomNav extends StatelessWidget {
  /// 0 Home, 1 Phrases, 2 Playlists, 3 Quiz, 4 Profile.
  final int activeIndex;
  final bool isLoggedIn;
  final ValueChanged<int> onTap;

  /// Home page only (Ali, 30 Dec 2026): the Quiz and Profile
  /// buttons carry the background gradient of their own page,
  /// so each button previews the page it opens. Every other
  /// page leaves this off and keeps the plain white slots.
  final bool tintQuizProfile;

  const MobileBottomNav({
    super.key,
    required this.activeIndex,
    required this.isLoggedIn,
    required this.onTap,
    this.tintQuizProfile = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = <({IconData icon, String label})>[
      // Play destination (Ali, 30 Dec 2026): «یادگیری» with the
      // play icon, exactly like the web main menu's first item
      // (mdi-play + learning); active item stays #D6F0FD below.
      (icon: Icons.play_arrow, label: s.learning),
      (icon: Icons.grid_view, label: s.phrases),
      (icon: Icons.queue_music, label: s.playlists),
      (icon: Icons.school, label: s.quiz),
      (
        icon: isLoggedIn ? Icons.account_circle : Icons.login,
        // Logged out, the toolbar shows Login, not Profile
        // (Ali, 26 Dec 2026).
        label: isLoggedIn ? s.profile : s.login,
      ),
    ];
    // Exact page-background gradients (Ali, 30 Dec 2026):
    // Quiz mint #CFFFEB -> sky #E8F7FF -> white, Profile
    // turquoise #D9F7F3 -> sky #E1F5FE -> #CFFAFE. The
    // profile tint applies only while the slot really is
    // Profile; signed out it is Login and stays white.
    Gradient? slotGradient(int i) {
      if (!tintQuizProfile || i == activeIndex) return null;
      if (i == 3) {
        return const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0, 0.45, 1],
          colors: [Color(0xFFCFFFEB), Color(0xFFE8F7FF), Colors.white],
        );
      }
      if (i == 4 && isLoggedIn) {
        return const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0, 0.42, 1],
          colors: [Color(0xFFD9F7F3), Color(0xFFE1F5FE), Color(0xFFCFFAFE)],
        );
      }
      return null;
    }

    return Material(
      color: Colors.white,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.secondary, width: 1.5),
          ),
        ),
        // App height ends AT the Android system navigation
        // bar (back/circle/square): bottom safe-area inset
        // ON, so this toolbar sits fully visible and tappable
        // directly above the system bar, never under it
        // (Ali, 26 Dec 2026).
        child: SafeArea(
          top: false,
          bottom: true,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    // Active page: the WHOLE button background
                    // is very light blue #D6F0FD (Ali, 27 Dec
                    // 2026, replacing lime #CDDC39) — navy
                    // icon/label stays readable on it. Not a
                    // pill around the icon, not a border ring.
                    // The active item also grows a little with
                    // a smooth animated scale (Ali, 28 Dec
                    // 2026): Transform scale only, so layout,
                    // slot widths and tap targets never jump.
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        color: slotGradient(i) == null
                            ? (i == activeIndex
                                  ? const Color(0xFFD6F0FD)
                                  : Colors.white)
                            : null,
                        gradient: slotGradient(i),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => onTap(i),
                          child: AnimatedScale(
                            scale: i == activeIndex ? 1.18 : 1.0,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutBack,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  items[i].icon,
                                  size: 24,
                                  color: i == activeIndex
                                      ? AppColors.navyDeep
                                      : const Color(0xFF5C6B8A),
                                ),
                                const SizedBox(height: 2),
                                FaText(
                                  items[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: i == activeIndex
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: i == activeIndex
                                        ? AppColors.navyDeep
                                        : const Color(0xFF5C6B8A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom nav that floats away and back (Ali, 25 Dec 2026):
/// tapping empty space slides it gently down while it fades
/// out; tapping empty space again slides it back up. The
/// layout height shrinks with it, so the page reclaims the
/// space instead of leaving a blank strip.
class CollapsibleMobileBottomNav extends StatelessWidget {
  final bool visible;
  final Widget child;

  const CollapsibleMobileBottomNav({
    super.key,
    required this.visible,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: Alignment.topCenter,
        heightFactor: visible ? 1 : 0,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          offset: visible ? Offset.zero : const Offset(0, 1),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
            opacity: visible ? 1 : 0,
            child: IgnorePointer(ignoring: !visible, child: child),
          ),
        ),
      ),
    );
  }
}
