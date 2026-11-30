import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Income and spending of one period, in one currency. [spent] is positive for
/// money going out.
typedef IncomeExpense = ({String label, Decimal income, Decimal spent});

/// Income and spending side by side per period. Touch or hover for exact
/// amounts. Blue and orange rather than the green and red of amounts, so that
/// they can be told apart without seeing those.
class IncomeExpenseChart extends StatelessWidget {
  /// Oldest first; not empty.
  final List<IncomeExpense> periods;
  final String Function(Decimal) format;

  const IncomeExpenseChart({
    required this.periods,
    required this.format,
    super.key,
  });

  static Color _income(ThemeData theme) =>
      theme.brightness == Brightness.light
          ? const Color(0xFF257DE0)
          : const Color(0xFF338CED);

  static Color _spent(ThemeData theme) => theme.brightness == Brightness.light
      ? const Color(0xFFF47230)
      : const Color(0xFFE76624);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final compact = NumberFormat.compact();

    BarChartRodData rod(Decimal amount, Color color) {
      const round = Radius.circular(4);
      return BarChartRodData(
        toY: amount.toDouble(),
        color: color,
        width: 10,
        borderRadius: amount < Decimal.zero
            ? const BorderRadius.vertical(bottom: round)
            : const BorderRadius.vertical(top: round),
      );
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendItem('Income', _income(theme)),
            const SizedBox(width: 16),
            _LegendItem('Expenses', _spent(theme)),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // As many labels as fit, always including the latest.
              final fit = ((box.maxWidth - 56) / 64).floor().clamp(1, 12);
              final every = (periods.length / fit).ceil();
              return BarChart(
                duration: Duration.zero,
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  barGroups: [
                    for (final (i, p) in periods.indexed)
                      BarChartGroupData(x: i, barsSpace: 2, barRods: [
                        rod(p.income, _income(theme)),
                        rod(p.spent, _spent(theme)),
                      ]),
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
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          return (periods.length - 1 - i) % every != 0
                              ? const SizedBox.shrink()
                              : SideTitleWidget(
                                  meta: meta,
                                  child:
                                      Text(periods[i].label, style: labelStyle),
                                );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchExtraThreshold: const EdgeInsets.all(8),
                    touchTooltipData: BarTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      maxContentWidth: 200,
                      getTooltipColor: (_) => scheme.inverseSurface,
                      getTooltipItem: (_, i, _, rod) {
                        final p = periods[i];
                        return BarTooltipItem(
                          '${p.label}\n'
                          '${rod == 0 ? 'Income' : 'Expenses'} '
                          '${format(rod == 0 ? p.income : p.spent)}',
                          theme.textTheme.bodySmall!
                              .copyWith(color: scheme.onInverseSurface),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendItem(this.label, this.color);

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}
