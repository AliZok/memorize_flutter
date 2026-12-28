import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'fa_text.dart';

/// One shared page-title style for every page (Ali, 26 Dec
/// 2026): the title sits in the centre and the gap to the
/// next line/element below it is the same on every page, so
/// all pages share one unity. Titles are centred even in
/// Persian (this overrides the right-align rule for titles
/// only; other Persian sentences stay right-aligned and the
/// layout stays LTR).
class PageTitle extends StatelessWidget {
  final String text;
  final Color color;
  final double fontSize;

  const PageTitle(
    this.text, {
    super.key,
    this.color = AppColors.navyDeep,
    this.fontSize = PageTitle.fontSizeValue,
  });

  /// Shared title size on every page.
  static const double fontSizeValue = 32;

  /// Shared gap between a page title and the next element.
  static const double spacingAfter = 16;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: FaText(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ),
        const SizedBox(height: PageTitle.spacingAfter),
      ],
    );
  }
}
