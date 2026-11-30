import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../services/reports/running_totals.dart';

/// A running total over time as a stepped line, held at its last value up to
/// today. Touch or hover for exact amounts. Draws a single series, so the
/// caller's title names it.
///
/// Chart coordinates are doubles; anything shown as text comes from the
/// original [Decimal]s via [format].
class TimeLineChart extends StatelessWidget {
  /// Oldest first; not empty.
  final List<SeriesPoint> points;
  final String Function(Decimal) format;

  /// Extends the line to this day when it is after the last point. Defaults to
  /// the current date.
  final DateTime? until;

  const TimeLineChart({
    required this.points,
    required this.format,
    this.until,
    super.key,
  });

  static double _x(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch /
      Duration.millisecondsPerDay;

  static DateTime _day(double x) => DateTime.fromMillisecondsSinceEpoch(
      (x * Duration.millisecondsPerDay).round(),
      isUtc: true);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = until ?? DateTime.now();
    final shown = [
      ...points,
      if (_x(today) > _x(points.last.date))
        SeriesPoint(today, points.last.value),
    ];
    final spots = [
      for (final p in shown) FlSpot(_x(p.date), p.value.toDouble()),
    ];
    final first = spots.first.x;
    final days = spots.last.x - first;
    final low = spots.map((s) => s.y).reduce(math.min);
    final high = spots.map((s) => s.y).reduce(math.max);
    final pad = high == low ? math.max(high.abs() * 0.1, 1.0) : (high - low) * 0.1;
    // Short spans need the day to tell labels apart, long ones the year.
    final dateLabel = days > 3 * 365
        ? DateFormat.y()
        : days > 90
            ? DateFormat.yMMM()
            : DateFormat.MMMd();
    final labelStyle = theme.textTheme.bodySmall
        ?.copyWith(color: scheme.onSurfaceVariant);
    final compact = NumberFormat.compact();

    return Semantics(
      label: 'Line chart from ${DateFormat.yMMMd().format(points.first.date)}, '
          'now ${format(points.last.value)}',
      child: LineChart(
        duration: Duration.zero,
        LineChartData(
          minX: first,
          baselineX: first, // date labels count from here
          maxX: days == 0 ? first + 1 : spots.last.x,
          minY: low - pad,
          maxY: high + pad,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              color: scheme.primary,
              isStepLineChart: true,
              lineChartStepData: const LineChartStepData(
                  stepDirection: LineChartStepData.stepDirectionForward),
              isStrokeCapRound: true,
              dotData: FlDotData(
                checkToShowDot: (spot, _) => spot == spots.last,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4,
                  color: scheme.primary,
                  strokeWidth: 2,
                  strokeColor: scheme.surface,
                ),
              ),
            ),
          ],
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: scheme.outlineVariant, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 56,
                minIncluded: false,
                maxIncluded: false,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(compact.format(value), style: labelStyle),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                interval: math.max(1, (days / 3).floorToDouble()),
                maxIncluded: false,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(dateLabel.format(_day(value)), style: labelStyle),
                ),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchSpotThreshold: 24,
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              maxContentWidth: 200,
              getTooltipColor: (_) => scheme.inverseSurface,
              getTooltipItems: (touched) => [
                for (final spot in touched)
                  LineTooltipItem(
                    '${DateFormat.yMMMd().format(shown[spot.spotIndex].date)}\n'
                    '${format(shown[spot.spotIndex].value)}',
                    theme.textTheme.bodySmall!
                        .copyWith(color: scheme.onInverseSurface),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
