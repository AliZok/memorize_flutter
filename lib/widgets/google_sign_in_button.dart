import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/language_service.dart';
import 'fa_text.dart';

/// Google sign-in as just the familiar multicolour "G" icon
/// button (Ali, 26 Dec 2026) — the standard public Google
/// button look, no big submit bar. When the UI language is
/// label sits under the icon in the UI language.
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool loading;
  final bool showPersianLabel;

  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.loading = false,
    this.showPersianLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.white,
          shape: const CircleBorder(side: BorderSide(color: Color(0xFFDADCE0))),
          elevation: 1,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: loading ? null : onPressed,
            child: SizedBox(
              width: 56,
              height: 56,
              child: Center(
                child: loading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const CustomPaint(
                        size: Size(28, 28),
                        painter: _GoogleGPainter(),
                      ),
              ),
            ),
          ),
        ),
        if (showPersianLabel) ...[
          const SizedBox(height: 6),
          FaText(
            S.of(context).googleLogin,
            style: TextStyle(color: Color(0xFF5C6B8A), fontSize: 12),
          ),
        ],
      ],
    );
  }
}

/// The Google "G": red top, yellow left, green bottom,
/// blue right side with its horizontal bar.
class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.18;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    Paint arc(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    // Angles in radians, 0 = 3 o'clock, clockwise.
    canvas.drawArc(
      rect,
      -0.35 * math.pi,
      0.75 * math.pi,
      false,
      arc(const Color(0xFFEA4335)),
    ); // red, top
    canvas.drawArc(
      rect,
      0.40 * math.pi,
      0.65 * math.pi,
      false,
      arc(const Color(0xFFFBBC05)),
    ); // yellow, left
    canvas.drawArc(
      rect,
      1.05 * math.pi,
      0.60 * math.pi,
      false,
      arc(const Color(0xFF34A853)),
    ); // green, bottom
    canvas.drawArc(
      rect,
      1.65 * math.pi,
      0.35 * math.pi,
      false,
      arc(const Color(0xFF4285F4)),
    ); // blue, right
    // Blue horizontal bar of the G.
    final bar = Paint()..color = const Color(0xFF4285F4);
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.48,
        size.height * 0.5 - stroke / 2,
        size.width * 0.52,
        stroke,
      ),
      bar,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
