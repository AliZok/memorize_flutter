import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'loading_progress_bar.dart';

/// The one submit/start button model for the whole app.
/// Colour and style are exactly the current Start Quiz
/// button (Ali, 26 Dec 2026): full width, 140 tall,
/// background #8ADAF0, text #374F96, radius 7,
/// font 20 / w700. Every submit button and the شروع
/// button use this same model; only دیدن عبارات passes
/// its second colour in.
///
/// While [loading] the designed progress bar runs inside
/// the button instead of a spinner: set loading FIRST, let
/// it paint, then do the work, and clear it only when
/// everything is done.
class SubmitButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool loading;
  final Widget child;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const SubmitButton({
    super.key,
    required this.onPressed,
    this.loading = false,
    required this.child,
    this.backgroundColor,
    this.foregroundColor,
  });

  static const double height = 140;
  static const Color background = AppColors.saveBtn; // #8ADAF0
  static const Color foreground = Color(0xFF374F96);

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? background;
    final fg = foregroundColor ?? foreground;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: 0.55),
          disabledForegroundColor: fg.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        child: loading
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: LoadingProgressBar(rounded: true),
              )
            : child,
      ),
    );
  }
}
