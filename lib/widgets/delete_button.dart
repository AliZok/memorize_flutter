import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'fa_text.dart';

/// The one delete button for the whole app (Ali, 21 Dec 2026):
/// every delete action uses this widget so they all look the
/// same everywhere.
///
/// Its colour is the app's close-button colour,
/// [AppColors.closePink] — the pink #ec55a5 family (translucent,
/// white icon on top, square 7px corners like the close/back
/// buttons). The labelled variant uses the same pink at full
/// opacity so white label text stays readable on light
/// backgrounds (e.g. the confirm dialog).
///
/// Icon-only by default (square, [size] × [size]); pass [label]
/// for a full-width labelled button. While [loading] is true a
/// white spinner replaces the icon/label and taps are ignored,
/// matching the app's loading-first delete flows.
class DeleteButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool loading;
  final double size;
  final double iconSize;
  final String? label;
  final String? loadingLabel;

  const DeleteButton({
    super.key,
    required this.onPressed,
    this.loading = false,
    this.size = 36,
    this.iconSize = 18,
    this.label,
    this.loadingLabel,
  });

  /// Close-button pink, exactly as the close buttons use it.
  static const Color color = AppColors.closePink;

  /// The same pink (#ec55a5) at full opacity, for labelled
  /// buttons where the translucent close colour would wash
  /// out white text.
  static const Color solidColor = Color(0xFFEC55A5);

  @override
  Widget build(BuildContext context) {
    final onTap = loading ? null : onPressed;
    if (label != null) {
      return Material(
        color: solidColor,
        borderRadius: BorderRadius.circular(7),
        elevation: 3,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
            child: loading
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      ),
                      if (loadingLabel != null) ...[
                        const SizedBox(width: 8),
                        FaText(
                          loadingLabel!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  )
                : FaText(
                    label!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      );
    }
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          width: size,
          height: size,
          child: loading
              ? const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  ),
                )
              : Icon(Icons.delete, color: Colors.white, size: iconSize),
        ),
      ),
    );
  }
}
