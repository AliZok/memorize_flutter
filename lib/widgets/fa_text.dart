import 'package:flutter/material.dart';

/// A Text that sets its own direction from its content
/// (Ali, 28 Dec 2026): every Persian word/sentence element
/// is RTL so punctuation (., ؟ ! ، :) lands at the end of
/// the sentence, never at its start. English/word text
/// stays LTR. Layout positions never mirror — only the
/// text element itself carries the direction.
class FaText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;

  const FaText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.maxLines,
    this.overflow,
    this.softWrap,
  });

  static final RegExp _persian = RegExp(
    r'[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

  static bool hasPersian(String value) => _persian.hasMatch(value);

  /// Direction for a string: RTL when it contains Persian,
  /// LTR otherwise.
  static TextDirection directionOf(String value) =>
      hasPersian(value) ? TextDirection.rtl : TextDirection.ltr;

  @override
  Widget build(BuildContext context) {
    return Text(
      data,
      style: style,
      textAlign: textAlign,
      textDirection: textDirection ?? directionOf(data),
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
    );
  }
}
