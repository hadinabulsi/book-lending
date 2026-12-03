import 'dart:math' as math;

import 'package:book_lending/core/bidi.dart';
import 'package:book_lending/core/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// One slice or bar of a chart.
class ChartEntry {
  final String label;
  final int value;
  final Color color;
  const ChartEntry(this.label, this.value, this.color);
  @override
  bool operator ==(Object other) =>
      other is ChartEntry &&
      other.label == label &&
      other.value == value &&
      other.color == color;
  @override
  int get hashCode => Object.hash(label, value, color);
}

/// Donut chart drawn with a CustomPainter; the total sits in the middle.
class DonutChart extends StatelessWidget {
  final List<ChartEntry> entries;
  final String centerLabel;
  const DonutChart(this.entries, {required this.centerLabel, super.key});

  @override
  Widget build(BuildContext context) {
    final total = entries.fold<int>(0, (a, e) => a + e.value);
    return Semantics(
      label:
          '$centerLabel $total: ${entries.where((e) => e.value > 0).map((e) => '${e.label} ${e.value}').join(', ')}',
      child: SizedBox(
        width: 150,
        height: 150,
        child: CustomPaint(
          painter: DonutPainter(entries),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$total',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    height: 1.1,
                  ),
                ),
                Text(
                  centerLabel,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DonutPainter extends CustomPainter {
  final List<ChartEntry> entries;
  DonutPainter(this.entries);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 20.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final total = entries.fold<int>(0, (a, e) => a + e.value);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.line.withValues(alpha: .6);
    canvas.drawArc(arc, 0, math.pi * 2, false, track);
    if (total == 0) return;
    const gap = 0.04; // radians between slices
    var start = -math.pi / 2;
    final live = entries.where((e) => e.value > 0).toList();
    for (final e in live) {
      final sweep = e.value / total * math.pi * 2;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt
        ..color = e.color;
      final g = live.length > 1 ? gap : 0.0;
      canvas.drawArc(arc, start + g / 2, math.max(sweep - g, 0.001), false, p);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(DonutPainter old) => !listEquals(old.entries, entries);
}

/// Vertical bar chart drawn with a CustomPainter. Values sit above the bars; the full
/// labels are in the legend below because category names are long.
class BarChart extends StatelessWidget {
  final List<ChartEntry> entries;
  const BarChart(this.entries, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: entries.map((e) => '${e.label} ${e.value}').join(', '),
      child: SizedBox(
        height: 150,
        width: double.infinity,
        child: CustomPaint(painter: BarPainter(entries)),
      ),
    );
  }
}

class BarPainter extends CustomPainter {
  final List<ChartEntry> entries;
  BarPainter(this.entries);

  @override
  void paint(Canvas canvas, Size size) {
    if (entries.isEmpty) return;
    final maxV = entries.fold<int>(1, (a, e) => math.max(a, e.value));
    const top = 20.0; // room for the value label
    final base = size.height;
    final chartH = base - top;
    final slot = size.width / entries.length;
    final barW = math.min(slot * 0.56, 44.0);
    final grid = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), grid);
    canvas.drawLine(
      Offset(0, top),
      Offset(size.width, top),
      grid..color = AppColors.line.withValues(alpha: .5),
    );
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final h = e.value == 0 ? 2.0 : math.max(e.value / maxV * chartH, 6.0);
      final cx = slot * i + slot / 2;
      final r = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, base - h, barW, h),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
      );
      canvas.drawRRect(r, Paint()..color = e.color);
      final tp = TextPainter(
        text: TextSpan(
          text: '${e.value}',
          style: const TextStyle(
            fontFamily: kFontFamily,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, base - h - tp.height - 3));
    }
  }

  @override
  bool shouldRepaint(BarPainter old) => !listEquals(old.entries, entries);
}

/// Legend row: colour dot, label, value and share.
Widget chartLegend(List<ChartEntry> entries) {
  final total = entries.fold<int>(0, (a, e) => a + e.value);
  return Column(
    children: [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: e.color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: dataText(
                  e.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                '${e.value}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  total == 0 ? '0%' : '${(e.value * 100 / total).round()}%',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
