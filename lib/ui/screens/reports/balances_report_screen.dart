import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/account.dart';
import '../../../models/currency.dart';
import '../../../models/ids.dart';
import '../../../providers/balances_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../providers/ledger_provider.dart';
import '../../../services/query/ledger_group.dart';
import '../../../services/query/ledger_query.dart';
import '../../../services/reports/balances.dart';
import '../../account_actions.dart';
import '../../format/account_display.dart';
import '../../format/money.dart';
import '../../widgets/section_header.dart';
import 'net_worth_report_screen.dart' show holdingsFilter;
import 'report_scaffold.dart';

/// What every asset and liability account holds, with totals per currency. A
/// date range shows the balances at its end.
class BalancesReportScreen extends ConsumerWidget {
  const BalancesReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);

    return ReportScaffold(
      title: 'Account balances',
      showCategories: false,
      query: (filter) => LedgerQuery(
        filter: holdingsFilter(filter, accounts),
        groupBy: const [
          GroupDimension.byAccount(),
          GroupDimension.byCurrency(),
        ],
      ),
      body: (context, filter, result) {
        final balances = balancesFrom(result);
        final ids = holdingsFilter(filter, accounts).accounts!;
        final shown = [
          for (final a in accounts)
            // A deleted account only matters while it still holds something.
            if (ids.contains(a.id) &&
                (!a.deleted ||
                    (balances[a.id]?.values ?? const <Decimal>[])
                        .any((v) => v != Decimal.zero)))
              a,
        ]..sort((a, b) => a.path.compareTo(b.path));
        if (shown.isEmpty) return const [];

        Widget amounts(Map<CurrencyCode, Decimal> values, {bool bold = false}) =>
            _Amounts(inDisplayOrder(values, first), currencies, bold: bold);
        Widget total(String label, Iterable<Account> of) => ListTile(
              title: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: amounts(netWorth(balances, of), bold: true),
            );

        return [
          for (final (type, label) in [
            (AccountType.asset, 'Assets'),
            (AccountType.liability, 'Liabilities'),
          ])
            if (shown.where((a) => a.type == type).toList() case final group
                when group.isNotEmpty) ...[
              SectionHeader(label),
              for (final account in group)
                ListTile(
                  leading: Icon(account.type.icon),
                  title: Text(account.path),
                  subtitle: account.deleted ? const Text('Deleted') : null,
                  trailing: amounts(balances[account.id] ?? const {}),
                  onTap: () => openAccount(context, account.id),
                ),
              total('Total ${label.toLowerCase()}', group),
              const Divider(),
            ],
          total('Net worth', shown),
        ];
      },
    );
  }
}

/// One line per currency.
class _Amounts extends StatelessWidget {
  final List<MapEntry<CurrencyCode, Decimal>> amounts;
  final Map<CurrencyCode, Currency> currencies;
  final bool bold;

  const _Amounts(this.amounts, this.currencies, {this.bold = false});

  @override
  Widget build(BuildContext context) => Text(
        amounts.isEmpty
            ? '—'
            : [
                for (final MapEntry(:key, :value) in amounts)
                  formatMoney(value, key, currencies),
              ].join('\n'),
        textAlign: TextAlign.right,
        style: Theme.of(context)
            .textTheme
            .bodyLarge
            ?.copyWith(fontWeight: bold ? FontWeight.w600 : null),
      );
}
