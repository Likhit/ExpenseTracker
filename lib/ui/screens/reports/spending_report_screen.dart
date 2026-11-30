import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/category.dart';
import '../../../models/ids.dart';
import '../../../models/path_helper.dart';
import '../../../models/transaction.dart';
import '../../../providers/balances_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../providers/ledger_provider.dart';
import '../../../providers/transactions_filter_provider.dart';
import '../../../services/query/ledger_filter.dart';
import '../../../services/reports/spending.dart';
import '../../format/money.dart';
import '../../widgets/category_visuals.dart';
import '../../widgets/transactions_list.dart';
import 'report_scaffold.dart';

/// Expenses by category, one ranking per currency. Tapping a category breaks it
/// down until there is nothing left to break down, then lists the transactions.
class SpendingReportScreen extends ConsumerWidget {
  /// The category being broken down; null at the top.
  final CategoryPath? within;

  /// The only currency to show; null for all.
  final CurrencyCode? currency;

  const SpendingReportScreen({this.within, this.currency, super.key});

  LedgerFilter _filter(TransactionsFilter filter) {
    var result = filter.applyTo(spendingFilter);
    if (within case final category?) {
      result = narrowToCategory(result, category);
    }
    if (currency case final code?) {
      result = result.copyWith(currencies: {code});
    }
    return result;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final rootsByPath = {
      for (final c in categories)
        if (!c.path.value.contains('::')) c.path: c,
    };
    final depth = within == null ? 1 : within!.value.split('::').length + 1;

    return ReportScaffold(
      title: within?.value ?? 'Spending by category',
      query: (filter) => spendingQuery(_filter(filter), depth: depth),
      body: (context, filter, result) {
        final spending = spendingFrom(result);
        final totals = {
          for (final MapEntry(:key, :value) in spending.entries)
            key: value.fold(Decimal.zero, (sum, row) => sum + row.amount),
        };
        return [
          for (final MapEntry(key: code, value: total)
              in inDisplayOrder(totals, first)) ...[
            _Total(formatMoney(total, code, currencies)),
            for (final row in spending[code]!)
              _Row(
                row: row,
                within: within,
                root: rootsByPath[row.category?.truncated(1)],
                total: total,
                largest: spending[code]!.first.amount,
                amount: formatMoney(row.amount, code, currencies),
                onTap: () => _open(context, filter, row, code),
              ),
          ],
        ];
      },
    );
  }

  void _open(BuildContext context, TransactionsFilter filter, SpendingRow row,
      CurrencyCode code) {
    final category = row.category;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => category != null && row.hasBreakdown
          ? SpendingReportScreen(within: category, currency: code)
          : SpendingTransactionsScreen(
              category: category,
              filter: _filter(filter).copyWith(currencies: {code}),
            ),
    ));
  }
}

class _Total extends StatelessWidget {
  final String amount;

  const _Total(this.amount);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Text('$amount spent',
            style: Theme.of(context).textTheme.titleLarge),
      );
}

class _Row extends StatelessWidget {
  final SpendingRow row;
  final CategoryPath? within;
  final Category? root;
  final Decimal total;
  final Decimal largest;
  final String amount;
  final VoidCallback onTap;

  const _Row({
    required this.row,
    required this.within,
    required this.root,
    required this.total,
    required this.largest,
    required this.amount,
    required this.onTap,
  });

  String get _label {
    final category = row.category;
    if (category == null) return 'Uncategorized';
    if (category == within) return '${category.value} (directly)';
    return within == null
        ? category.value
        : category.value.substring(within!.value.length + 2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = parseCategoryColor(root?.color) ?? scheme.secondary;
    final spent = row.amount > Decimal.zero;
    // Shares and bar lengths are only drawn, so doubles are fine.
    final share = spent && total > Decimal.zero
        ? (row.amount / total).toDouble()
        : null;
    final length = spent ? (row.amount / largest).toDouble() : 0.0;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: tint.withValues(alpha: 0.2),
        foregroundColor: tint,
        child: Icon(categoryIconFor(root?.icon)),
      ),
      title: Row(
        children: [
          Expanded(child: Text(_label, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(amount),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: math.min(1, length),
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius:
                          const BorderRadius.horizontal(right: Radius.circular(4)),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                share == null ? '' : NumberFormat.percentPattern().format(share),
                textAlign: TextAlign.right,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// The transactions behind one row: those in exactly [category], or without a
/// category when null, that match [filter].
class SpendingTransactionsScreen extends ConsumerWidget {
  final CategoryPath? category;
  final LedgerFilter filter;

  const SpendingTransactionsScreen({
    required this.category,
    required this.filter,
    super.key,
  });

  bool _matches(Transaction tx) =>
      filter.apply(tx).any((leg) => leg.categoryPath == category);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(category?.value ?? 'Uncategorized')),
      body: ref.watch(transactionsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Failed to load: $e')),
            data: (all) {
              final txs = all.where(_matches).toList()..sort(newestFirst);
              return txs.isEmpty
                  ? const Center(child: Text('Nothing to show.'))
                  : TransactionsList(
                      transactions: txs,
                      accountsById: {for (final a in accounts) a.id: a},
                      currenciesByCode: ref.watch(currenciesByCodeProvider),
                    );
            },
          ),
    );
  }
}
