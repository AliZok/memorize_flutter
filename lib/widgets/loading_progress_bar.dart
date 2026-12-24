import 'package:flutter/material.dart';

/// Reusable theme progress bar (Ali, 21 Dec 2026), mirroring the web
/// LoadingProgressBar exactly: 10px tall, sky track
/// rgba(134, 212, 248, 0.45), a 40%-wide fill with the
/// #1173c6 -> #6cd4e7 -> #cfffeb gradient sliding from -60% to
/// 210% of its own width, 0.9s ease-in-out, alternating forever.
///
/// Loading-first rule: show it as the FIRST action, let it paint,
/// do the fetch/render work, and only remove it after everything
/// is done and on page.
class LoadingProgressBar extends StatefulWidget {
  final double height;

  /// Fully rounded track (inside buttons/cards). The default keeps
  /// the web bar's 12px top corners for top-of-page use.
  final bool rounded;

  const LoadingProgressBar({super.key, this.height = 10, this.rounded = false});

  @override
  State<LoadingProgressBar> createState() => _LoadingProgressBarState();
}

class _LoadingProgressBarState extends State<LoadingProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _slide = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.rounded
        ? BorderRadius.circular(999)
        : const BorderRadius.vertical(top: Radius.circular(12));
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          color: const Color(0x7386D4F8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final fillWidth = constraints.maxWidth * 0.4;
              return AnimatedBuilder(
                animation: _slide,
                builder: (context, child) {
                  // Web keyframes: translateX(-60%) -> translateX(210%),
                  // percentages of the fill's own width.
                  final left = (-0.6 + _slide.value * 2.7) * fillWidth;
                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: left,
                        top: 0,
                        bottom: 0,
                        width: fillWidth,
                        child: child!,
                      ),
                    ],
                  );
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF1173C6),
                        Color(0xFF6CD4E7),
                        Color(0xFFCFFFEB),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
