import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'loading_progress_bar.dart';

/// The one submit button for the whole app (Ali, 24 Dec 2026):
/// exactly the web admin/uploader submit (AdminUploaderView.vue
/// `.submit-btn`, branch `auth`) — full width, 140px tall,
/// #8adaf0 background, #374f96 text.
///
/// While [loading] the designed progress bar runs inside the
/// button instead of a spinner: set loading FIRST, let it paint,
/// then do the work, and clear it only when everything is done.
class SubmitButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool loading;
  final Widget child;

  const SubmitButton({
    super.key,
    required this.onPressed,
    this.loading = false,
    required this.child,
  });

  static const double height = 140;
  static const Color foreground = Color(0xFF374F96);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.saveBtn,
          foregroundColor: foreground,
          disabledBackgroundColor: AppColors.saveBtn.withValues(alpha: 0.55),
          disabledForegroundColor: foreground.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
          ),
          textStyle: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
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
