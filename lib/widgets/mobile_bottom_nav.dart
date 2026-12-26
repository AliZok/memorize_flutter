import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/language_service.dart';
import '../theme/app_colors.dart';
import 'logo_data.dart';

/// Canonical mobile bottom navigation (Ali, 24 Dec 2026): the
/// frequent destinations that used to sit in the top corners
/// (categories menu, playlist dropdown, quiz/profile inside the
/// controls dropdown) relocated into one thumb-zone bar, matching
/// the web mobile view. Same handlers as before — this bar only
/// moves where they are tapped. 64dp tall plus the safe-area
/// inset, five equal slots, icon + 11sp label, >=48dp targets.
class MobileBottomNav extends StatelessWidget {
  /// 0 Home, 1 Phrases, 2 Playlists, 3 Quiz, 4 Profile.
  final int activeIndex;
  final bool isLoggedIn;
  final ValueChanged<int> onTap;

  const MobileBottomNav({
    super.key,
    required this.activeIndex,
    required this.isLoggedIn,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = <({IconData icon, String label})>[
      (icon: Icons.home_outlined, label: s.home),
      (icon: Icons.grid_view, label: s.phrases),
      (icon: Icons.queue_music, label: s.playlists),
      (icon: Icons.quiz, label: s.quiz),
      (icon: isLoggedIn ? Icons.account_circle : Icons.login, label: s.profile),
    ];
    return Material(
      color: Colors.white,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.secondary, width: 1.5),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => onTap(i),
                      // Site logo IS the Home button (Ali, 25 Dec
                      // 2026): it fills the whole button slot, no
                      // label under it (Ali, 26 Dec 2026). Cover
                      // fit fills without deforming the logo; the
                      // inset border marks the selected state.
                      child: i == 0
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(
                                  base64Decode(memorizeLogoBase64),
                                  fit: BoxFit.cover,
                                  semanticLabel: 'Memorize Me home',
                                ),
                                if (activeIndex == 0)
                                  Container(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: AppColors.secondary,
                                        width: 3,
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: i == activeIndex
                                        ? AppColors.secondary.withValues(
                                            alpha: 0.45,
                                          )
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Icon(
                                    items[i].icon,
                                    size: 24,
                                    color: i == activeIndex
                                        ? AppColors.navyDeep
                                        : const Color(0xFF5C6B8A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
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
