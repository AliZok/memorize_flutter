import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'fa_text.dart';

/// The app's notification (Ali, 30 Dec 2026, web parity):
/// fixed TOP-RIGHT, slides in from the right like the web
/// toast, teal gradient (#256f92 -> #3988b6 -> #4aa8c4 ->
/// #86d4f8), radius 14, sky border, mint top accent, bold
/// white text, and NO progress bar, ever. Every notification
/// goes through here so they can never drift apart.
OverlayEntry? _currentNotice;
Timer? _noticeTimer;

void showAppNotice(
  BuildContext context, {
  required String message,
  Widget? leading,
  IconData icon = Icons.notifications_active_outlined,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 3),
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _noticeTimer?.cancel();
  _currentNotice?.remove();
  _currentNotice = null;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) {
      final top = MediaQuery.of(context).padding.top + 12;
      final width = math.min(360.0, MediaQuery.of(context).size.width - 32);
      return Positioned(
        top: top,
        right: 16,
        width: width,
        child: _NoticeCard(
          message: message,
          leading: leading,
          icon: icon,
          actionLabel: actionLabel,
          onAction: onAction == null
              ? null
              : () {
                  _dismissNotice(entry);
                  onAction();
                },
          onDismiss: () => _dismissNotice(entry),
        ),
      );
    },
  );
  _currentNotice = entry;
  overlay.insert(entry);
  _noticeTimer = Timer(duration, () => _dismissNotice(entry));
}

void _dismissNotice(OverlayEntry entry) {
  _noticeTimer?.cancel();
  if (_currentNotice == entry) _currentNotice = null;
  if (entry.mounted) entry.remove();
}

class _NoticeCard extends StatefulWidget {
  final String message;
  final Widget? leading;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  const _NoticeCard({
    required this.message,
    required this.leading,
    required this.icon,
    required this.actionLabel,
    required this.onAction,
    required this.onDismiss,
  });

  @override
  State<_NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends State<_NoticeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Slide in from the right, web keyframe equivalent:
    // translateX(100% + 32px) -> 0 with a soft overshoot.
    final slide = Tween<Offset>(
      begin: const Offset(1.1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    return SlideTransition(
      position: slide,
      child: FadeTransition(
        opacity: _controller,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: widget.onDismiss,
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: [0, 0.45, 0.78, 1],
                  colors: [
                    Color(0xFF256F92),
                    Color(0xFF3988B6),
                    Color(0xFF4AA8C4),
                    Color(0xFF86D4F8),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.secondary.withValues(alpha: 0.65),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x73256F92),
                    blurRadius: 38,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Mint-to-sky accent line on the top edge.
                  Container(
                    height: 3,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.primary, AppColors.secondary],
                      ),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(14),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        if (widget.leading != null)
                          widget.leading!
                        else
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.secondary,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(
                              widget.icon,
                              color: AppColors.navyDeep,
                              size: 20,
                            ),
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FaText(
                            widget.message,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.45,
                            ),
                          ),
                        ),
                        if (widget.actionLabel != null &&
                            widget.onAction != null) ...[
                          const SizedBox(width: 10),
                          Material(
                            color: AppColors.secondary,
                            borderRadius: BorderRadius.circular(7),
                            child: InkWell(
                              onTap: widget.onAction,
                              borderRadius: BorderRadius.circular(7),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 9,
                                ),
                                child: FaText(
                                  widget.actionLabel!,
                                  style: const TextStyle(
                                    color: AppColors.navyDeep,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
