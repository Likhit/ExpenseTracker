import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import '../../../models/ids.dart';
import '../../../models/transaction.dart';
import '../../../providers/balances_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../services/query/ledger_group.dart';
import '../../../services/query/ledger_query.dart';
import '../../../services/reports/flow.dart';
import '../../../services/standard_views.dart';
import '../../format/money.dart';
import '../../format/transaction_display.dart';
import '../../widgets/charts/income_expense_chart.dart';
import 'report_scaffold.dart';

/// Income and expenses per month or week: a chart of the latest periods and a
/// table of all of them, per currency.
class IncomeExpenseReportScreen extends ConsumerStatefulWidget {
  const IncomeExpenseReportScreen({super.key});

  @override
  ConsumerState<IncomeExpenseReportScreen> createState() => _State();
}

class _State extends ConsumerState<IncomeExpenseReportScreen> {
  TimeBucket _bucket = TimeBucket.month;

  String _short(DateTime start) => (_bucket == TimeBucket.month
          ? DateFormat.yMMM()
          : DateFormat.MMMd())
      .format(start);

  String _long(DateTime start) => _bucket == TimeBucket.month
      ? DateFormat.yMMMM().format(start)
      : 'Week of ${DateFormat.yMMMd().format(start)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);

    return ReportScaffold(
      title: 'Income vs expenses',
      query: (filter) => LedgerQuery(
        filter: filter.applyTo(StandardView.flowFilter),
        groupBy: [
          GroupDimension.byTime(_bucket),
          const GroupDimension.byTransactionType(),
        ],
      ),
      body: (context, filter, result) {
        final flows = flowsFrom(result);
        final codes = {
          for (final flow in flows.values) ...[
            ...flow.income.keys,
            ...flow.expenses.keys,
          ],
        };
        if (codes.isEmpty) return const [];
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<TimeBucket>(
                segments: const [
                  ButtonSegment(value: TimeBucket.month, label: Text('Month')),
                  ButtonSegment(value: TimeBucket.week, label: Text('Week')),
                ],
                selected: {_bucket},
                onSelectionChanged: (s) => setState(() => _bucket = s.single),
              ),
            ),
          ),
          for (final MapEntry(key: code, value: _) in inDisplayOrder(
              {for (final code in codes) code: Decimal.zero}, first)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(code.value, style: theme.textTheme.titleMedium),
            ),
            Container(
              height: 260,
              padding: const EdgeInsets.only(left: 8, right: 16),
              child: IncomeExpenseChart(
                periods: [
                  for (final (start, flow) in recentFlows(flows, _bucket))
                    (
                      label: _short(start),
                      income: flow.income[code] ?? Decimal.zero,
                      spent: -(flow.expenses[code] ?? Decimal.zero),
                    ),
                ],
                format: (v) => formatMoney(v, code, currencies),
              ),
            ),
            for (final start in flows.keys.toList()
              ..sort((a, b) => b.compareTo(a)))
              if (flows[start]!.net.containsKey(code))
                _PeriodRow(
                  label: _long(start),
                  flow: flows[start]!,
                  code: code,
                  format: (v) => formatMoney(v, code, currencies),
                ),
          ],
        ];
      },
    );
  }
}

class _PeriodRow extends StatelessWidget {
  final String label;
  final Flow flow;
  final CurrencyCode code;
  final String Function(Decimal) format;

  const _PeriodRow({
    required this.label,
    required this.flow,
    required this.code,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final income = flow.income[code] ?? Decimal.zero;
    final expenses = flow.expenses[code] ?? Decimal.zero;
    final net = income + expenses;
    Color color(Decimal amount) => (amount < Decimal.zero
            ? TransactionType.expense
            : TransactionType.income)
        .amountColor(theme);

    return ListTile(
      title: Text(label),
      subtitle: Text('Income ${format(income)} · Expenses ${format(expenses)}'),
      trailing: Text(
        format(net),
        style: theme.textTheme.titleMedium?.copyWith(color: color(net)),
      ),
    );
  }
}
