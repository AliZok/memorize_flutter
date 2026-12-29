import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/language_service.dart';
import '../services/quiz_history_service.dart';
import '../theme/app_colors.dart';
import 'fa_text.dart';

/// Quiz scores over time for the profile (Ali, 28 Dec
/// 2026): time on the horizontal axis, percent vertical,
/// points joined by a line so the change is visible.
class QuizHistoryChart extends StatelessWidget {
  final List<QuizHistoryEntry> entries;

  const QuizHistoryChart({super.key, required this.entries});

  String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (entries.isEmpty) {
      return FaText(
        s.quizHistoryEmpty,
        textAlign: s.align,
        style: const TextStyle(color: Color(0xFF52708F), height: 1.6),
      );
    }
    final percents = entries.map((e) => e.percent).toList();
    final latest = percents.last;
    final best = percents.reduce(math.max);
    final average = (percents.reduce((a, b) => a + b) / percents.length)
        .round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _stat(s.latestScore, '$latest%')),
            Expanded(child: _stat(s.bestScore, '$best%')),
            Expanded(child: _stat(s.averageScore, '$average%')),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 180,
          child: CustomPaint(
            painter: _QuizHistoryPainter(entries),
            size: Size.infinite,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FaText(
              _date(entries.first.at),
              style: const TextStyle(
                color: Color(0xFF52708F),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (entries.length > 1)
              FaText(
                _date(entries.last.at),
                style: const TextStyle(
                  color: Color(0xFF52708F),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _stat(String label, String value) => Column(
    children: [
      FaText(
        value,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w900,
          color: AppColors.navy,
        ),
      ),
      FaText(
        label,
        style: const TextStyle(
          color: Color(0xFF52708F),
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _QuizHistoryPainter extends CustomPainter {
  final List<QuizHistoryEntry> entries;
  const _QuizHistoryPainter(this.entries);

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 34.0;
    const rightPad = 10.0;
    const topPad = 12.0;
    const bottomPad = 10.0;
    final plotW = size.width - leftPad - rightPad;
    final plotH = size.height - topPad - bottomPad;
    if (plotW <= 0 || plotH <= 0) return;

    Offset pointFor(int i) {
      // Time axis: real timestamps, so gaps between quiz
      // days show as gaps; a single entry sits centred.
      final first = entries.first.at.millisecondsSinceEpoch;
      final last = entries.last.at.millisecondsSinceEpoch;
      final x = last == first
          ? leftPad + plotW / 2
          : leftPad +
                plotW *
                    (entries[i].at.millisecondsSinceEpoch - first) /
                    (last - first);
      final y = topPad + plotH * (1 - entries[i].percent.clamp(0, 100) / 100);
      return Offset(x, y);
    }

    // Gridlines + percent labels at 0 / 50 / 100.
    final gridPaint = Paint()
      ..color = const Color(0xFFBAE6FD)
      ..strokeWidth = 1;
    for (final pct in [0, 50, 100]) {
      final y = topPad + plotH * (1 - pct / 100);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + plotW, y),
        gridPaint,
      );
      final label = TextPainter(
        text: TextSpan(
          text: '$pct%',
          style: const TextStyle(
            color: Color(0xFF52708F),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(leftPad - label.width - 6, y - 7));
    }

    final points = [for (var i = 0; i < entries.length; i++) pointFor(i)];

    if (points.length > 1) {
      // Soft area under the line, theme sky.
      final area = Path()..moveTo(points.first.dx, topPad + plotH);
      for (final point in points) {
        area.lineTo(point.dx, point.dy);
      }
      area.lineTo(points.last.dx, topPad + plotH);
      area.close();
      canvas.drawPath(
        area,
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.20),
      );
      final line = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        line.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = const Color(0xFF0891B2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }

    for (var i = 0; i < points.length; i++) {
      final isLatest = i == points.length - 1;
      canvas.drawCircle(
        points[i],
        isLatest ? 6 : 4.5,
        Paint()
          ..color = isLatest
              ? const Color(0xFF0369A1)
              : const Color(0xFF14B8A6),
      );
      canvas.drawCircle(
        points[i],
        isLatest ? 6 : 4.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_QuizHistoryPainter old) => old.entries != entries;
}
