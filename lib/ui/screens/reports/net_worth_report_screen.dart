import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/account.dart';
import '../../../models/ids.dart';
import '../../../providers/balances_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../providers/ledger_provider.dart';
import '../../../providers/transactions_filter_provider.dart';
import '../../../services/query/ledger_filter.dart';
import '../../../services/query/ledger_group.dart';
import '../../../services/query/ledger_query.dart';
import '../../../services/reports/balances.dart';
import '../../../services/reports/running_totals.dart';
import '../../format/money.dart';
import '../../widgets/charts/time_line_chart.dart';
import 'report_scaffold.dart';

/// The query filter for what [filter] selects of the user's assets and
/// liabilities, as held at the end of its date range. Earlier transactions
/// still count towards what is held.
LedgerFilter holdingsFilter(
        TransactionsFilter filter, Iterable<Account> accounts) =>
    LedgerFilter(
      accounts: {
        for (final a in accounts)
          if (a.countsToNetWorth &&
              (filter.accounts?.contains(a.id) ?? true))
            a.id,
      },
      to: filter.to,
    );

/// Assets minus liabilities over time, one chart per currency.
class NetWorthReportScreen extends ConsumerWidget {
  const NetWorthReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);
    final today = ref.watch(todayProvider);

    return ReportScaffold(
      title: 'Net worth trend',
      showCategories: false,
      query: (filter) => LedgerQuery(
        filter: holdingsFilter(filter, accounts),
        groupBy: const [GroupDimension.byTime(TimeBucket.day)],
      ),
      body: (context, filter, result) {
        final series = {
          for (final MapEntry(:key, :value) in runningTotals(result).entries)
            key: seriesFrom(value, filter.from),
        }..removeWhere((_, points) => points.isEmpty);
        final latest = <CurrencyCode, Decimal>{
          for (final MapEntry(:key, :value) in series.entries)
            key: value.last.value,
        };
        // A range still running ends today.
        final end = filter.to;
        final until = end != null && end.isBefore(today) ? end : today;
        return [
          for (final MapEntry(key: code, value: worth)
              in inDisplayOrder(latest, first)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(formatMoney(worth, code, currencies),
                  style: theme.textTheme.titleLarge),
            ),
            Container(
              height: 240,
              padding: const EdgeInsets.only(left: 8, right: 24),
              child: TimeLineChart(
                points: series[code]!,
                until: until,
                format: (v) => formatMoney(v, code, currencies),
              ),
            ),
          ],
        ];
      },
    );
  }
}
