import 'package:material_ui/material_ui.dart';

import '../../domain/amount.dart';
import '../../domain/day.dart';
import '../app_scope.dart';

/// Tracked numbers over time, as dots joined by a line. The scale runs from
/// the lowest to the highest value, which are written beside it.
class ValueChart extends StatelessWidget {
  const ValueChart({
    required this.values,
    required this.first,
    required this.last,
    required this.label,
    super.key,
  });

  final List<({Day day, Amount value})> values;
  final Day first;
  final Day last;

  /// What a screen reader says instead of the picture.
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: CustomPaint(
      size: const Size(double.infinity, 132),
      painter: _ChartPainter(
        values: values,
        first: first,
        last: last,
        line: context.colours.primary,
        grid: context.colours.outlineVariant,
        rtl: Directionality.of(context) == TextDirection.rtl,
      ),
    ),
  );
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.values,
    required this.first,
    required this.last,
    required this.line,
    required this.grid,
    required this.rtl,
  });

  final List<({Day day, Amount value})> values;
  final Day first;
  final Day last;
  final Color line;
  final Color grid;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 8.0;
    final area = Rect.fromLTRB(
      margin,
      margin,
      size.width - margin,
      size.height - margin,
    );
    final rule = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas
      ..drawLine(area.topLeft, area.topRight, rule)
      ..drawLine(area.bottomLeft, area.bottomRight, rule);
    if (values.isEmpty) return;

    final numbers = [for (final v in values) v.value.thousandths];
    final low = numbers.reduce((a, b) => a < b ? a : b);
    final high = numbers.reduce((a, b) => a > b ? a : b);
    final span = last.number - first.number;
    Offset place(({Day day, Amount value}) v) {
      final x = span == 0 ? 0.5 : (v.day.number - first.number) / span;
      final y = high == low ? 0.5 : (v.value.thousandths - low) / (high - low);
      return Offset(
        area.left + area.width * (rtl ? 1 - x : x),
        area.bottom - area.height * y,
      );
    }

    final points = values.map(place).toList();
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    final dot = Paint()..color = line;
    for (final point in points) {
      canvas.drawCircle(point, points.length > 45 ? 2.5 : 4, dot);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      values != old.values || line != old.line || grid != old.grid;
}
