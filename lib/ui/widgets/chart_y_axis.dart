import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A Y-axis scale with round tick values (0, 250, 500 … or 0, 1k, 2k …).
///
/// Charts scale their bars/lines against [max] (not the raw data maximum) so
/// every mark lines up with the tick labels drawn by [ChartYAxis].
class ChartAxisScale {
  const ChartAxisScale._(this.max, this.ticks);

  /// Top of the axis: the data maximum rounded up to a whole step.
  final double max;

  /// Tick values from 0 to [max], bottom to top.
  final List<double> ticks;

  /// Builds a scale of about [targetSteps] steps covering [maxValue]. With
  /// [wholeNumbers] the step is never fractional (for counts of items).
  factory ChartAxisScale.forMax(
    double maxValue, {
    int targetSteps = 4,
    bool wholeNumbers = false,
  }) {
    if (!maxValue.isFinite || maxValue <= 0) {
      // No data yet: show a single 0 line rather than invented numbers.
      return const ChartAxisScale._(1, [0]);
    }
    final raw = maxValue / targetSteps;
    final magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    final normalized = raw / magnitude;
    final multipliers = wholeNumbers && magnitude < 10
        ? const [1.0, 2.0, 5.0, 10.0]
        : const [1.0, 2.0, 2.5, 5.0, 10.0];
    var step =
        multipliers.firstWhere((m) => normalized <= m + 1e-9) * magnitude;
    if (wholeNumbers && step < 1) step = 1;
    final steps = (maxValue / step - 1e-9).ceil().clamp(1, 1000);
    return ChartAxisScale._(step * steps, [
      for (var i = 0; i <= steps; i++) step * i,
    ]);
  }

  /// Vertical position of [value] in a plot [plotHeight] tall whose top
  /// [topInset] pixels are kept free (value 0 sits at the bottom).
  double yFor(double value, double plotHeight, {double topInset = 0}) =>
      topInset + (plotHeight - topInset) * (1 - (value / max).clamp(0.0, 1.0));

  /// Draws a light horizontal gridline at every tick above 0.
  void paintGrid(
    Canvas canvas,
    Size size, {
    double? plotHeight,
    double topInset = 0,
    Color color = const Color(0x1F000000),
  }) {
    final height = plotHeight ?? size.height;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (final tick in ticks) {
      if (tick == 0) continue;
      final y = yFor(tick, height, topInset: topInset);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }
}

/// Compact money label for an axis: ₱0, ₱750, ₱1.5k, ₱2M.
String chartAxisMoney(double value) => '₱${chartAxisNumber(value)}';

/// Compact number label for an axis: 0, 12, 1.5k, 2M.
String chartAxisNumber(double value) {
  String trim(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  final abs = value.abs();
  if (abs >= 1000000) return '${trim(value / 1000000)}M';
  if (abs >= 1000) return '${trim(value / 1000)}k';
  if (abs < 1 && abs > 0) return value.toStringAsFixed(2);
  return trim(value);
}

/// Paints [ChartAxisScale.paintGrid] behind a chart's content.
class ChartGridPainter extends CustomPainter {
  const ChartGridPainter({
    required this.scale,
    required this.plotHeight,
    this.topInset = 0,
    this.color = const Color(0x1F000000),
  });

  final ChartAxisScale scale;
  final double plotHeight;
  final double topInset;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => scale.paintGrid(
    canvas,
    size,
    plotHeight: plotHeight,
    topInset: topInset,
    color: color,
  );

  @override
  bool shouldRepaint(covariant ChartGridPainter old) =>
      old.scale.max != scale.max ||
      old.scale.ticks.length != scale.ticks.length ||
      old.plotHeight != plotHeight ||
      old.topInset != topInset ||
      old.color != color;
}

/// The Y axis itself: tick labels, tick marks and the axis line, aligned to a
/// plot [plotHeight] tall (value 0 at its bottom). [height] can be taller than
/// the plot when the chart puts labels underneath it.
class ChartYAxis extends StatelessWidget {
  const ChartYAxis({
    super.key,
    required this.scale,
    required this.plotHeight,
    required this.label,
    this.topInset = 0,
    this.height,
    this.width = 48,
    this.color = const Color(0xFF8A817C),
    this.lineColor = const Color(0xFFD9D3CF),
  });

  final ChartAxisScale scale;
  final double plotHeight;
  final String Function(double value) label;
  final double topInset;
  final double? height;
  final double width;
  final Color color;
  final Color lineColor;

  @override
  Widget build(BuildContext context) {
    final top = scale.yFor(scale.max, plotHeight, topInset: topInset);
    return SizedBox(
      width: width,
      height: height ?? plotHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 0,
            top: scale.ticks.length > 1 ? top : plotHeight - 1,
            height: scale.ticks.length > 1 ? plotHeight - top : 1,
            child: Container(width: 1, color: lineColor),
          ),
          for (final tick in scale.ticks) ...[
            Positioned(
              right: 0,
              top: scale.yFor(tick, plotHeight, topInset: topInset) - 0.5,
              child: Container(width: 4, height: 1, color: lineColor),
            ),
            Positioned(
              left: 0,
              right: 7,
              top: scale.yFor(tick, plotHeight, topInset: topInset) - 7,
              child: Text(
                label(tick),
                key: ValueKey('y-axis-label-$tick'),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                textAlign: TextAlign.right,
                style: TextStyle(color: color, fontSize: 10, height: 1.2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
