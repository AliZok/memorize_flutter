import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Reusable theme progress bar (Ali, 21 Dec 2026), mirroring the web
/// LoadingProgressBar: show it as the FIRST action, let it paint,
/// do the work, then remove it. 10px tall by default.
class LoadingProgressBar extends StatelessWidget {
  final double height;
  const LoadingProgressBar({super.key, this.height = 10});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: const LinearProgressIndicator(
        backgroundColor: Color(0x7386D4F8),
        valueColor: AlwaysStoppedAnimation<Color>(AppColors.text2),
      ),
    );
  }
}
