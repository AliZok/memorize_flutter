import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Canonical mobile bottom navigation (Ali, 24 Dec 2026): the
/// frequent destinations that used to sit in the top corners
/// (categories menu, playlist dropdown, quiz/profile inside the
/// controls dropdown) relocated into one thumb-zone bar, matching
/// the web mobile view. Same handlers as before — this bar only
/// moves where they are tapped. 64dp tall plus the safe-area
/// inset, five equal slots, icon + 11sp label, >=48dp targets.
class MobileBottomNav extends StatelessWidget {
  /// 0 Home, 1 Categories, 2 Playlists, 3 Quiz, 4 Profile.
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
    final items = <({IconData icon, String label})>[
      (icon: Icons.home_outlined, label: 'Home'),
      (icon: Icons.grid_view, label: 'Categories'),
      (icon: Icons.queue_music, label: 'Playlists'),
      (icon: Icons.quiz, label: 'Quiz'),
      (icon: isLoggedIn ? Icons.account_circle : Icons.login, label: 'Profile'),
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
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: i == activeIndex
                                  ? AppColors.secondary.withValues(alpha: 0.45)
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
