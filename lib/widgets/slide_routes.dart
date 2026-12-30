import 'package:flutter/material.dart';

/// Slide-in page routes (Ali, 27 Dec 2026): the quiz page
/// enters from the left, the login page rises from the bottom.
///
/// Fixed toolbar (Ali, 30 Dec 2026): when the page changes,
/// only the page content above the bottom toolbar slides —
/// the toolbar itself must stay put and never slide with the
/// page. Every screen carries its own copy of the toolbar, so
/// during the transition the incoming page is clipped to the
/// area above the toolbar (64dp + the system bottom inset,
/// matching MobileBottomNav) and the toolbar already on
/// screen shows through, stationary, underneath. When the
/// slide finishes the clip lifts and the new page's own
/// toolbar — same bar, new active slot — takes over in the
/// exact same place. Popping runs the same clip in reverse.
Widget _slideAboveToolbar(
  BuildContext context,
  Animation<double> animation,
  Offset begin,
  Widget child,
) {
  final toolbarHeight = 64 + MediaQuery.of(context).viewPadding.bottom;
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final sliding = animation.value > 0 && animation.value < 1;
      return ClipRect(
        clipper: sliding ? _AboveToolbarClipper(toolbarHeight) : null,
        child: child,
      );
    },
    child: SlideTransition(
      position: Tween<Offset>(
        begin: begin,
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
      child: child,
    ),
  );
}

class _AboveToolbarClipper extends CustomClipper<Rect> {
  final double toolbarHeight;

  const _AboveToolbarClipper(this.toolbarHeight);

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, size.height - toolbarHeight);

  @override
  bool shouldReclip(_AboveToolbarClipper oldClipper) =>
      oldClipper.toolbarHeight != toolbarHeight;
}

PageRouteBuilder<T> _fixedToolbarRoute<T>(Widget page, Offset begin) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (context, animation, _, child) =>
        _slideAboveToolbar(context, animation, begin, child),
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 300),
  );
}

/// Quiz enters from the left, above the fixed toolbar.
PageRouteBuilder<T> slideFromLeftRoute<T>(Widget page) =>
    _fixedToolbarRoute<T>(page, const Offset(-1, 0));

/// Login rises from the bottom, emerging from behind the
/// fixed toolbar's top edge instead of covering it.
PageRouteBuilder<T> slideUpRoute<T>(Widget page) =>
    _fixedToolbarRoute<T>(page, const Offset(0, 1));

/// Ordinary page change (home/player/profile/register):
/// slides in from the right, above the fixed toolbar,
/// replacing the default Material transition that carried
/// the whole screen — toolbar included — with it.
PageRouteBuilder<T> slideFromRightRoute<T>(Widget page) =>
    _fixedToolbarRoute<T>(page, const Offset(1, 0));
