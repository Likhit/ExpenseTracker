import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/account.dart';
import '../../models/currency.dart';
import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../../providers/balances_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/transactions_filter_provider.dart';
import '../transaction_actions.dart';
import '../widgets/transaction_filter_bar.dart';
import '../widgets/transaction_row.dart';

/// Transactions destination. Filter bar across the top, reverse-chronological
/// list below in month sections and day groups, FAB → type chooser → entry
/// flow. Tap a row for details; its menu edits, duplicates, deletes or
/// restores.
class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(transactionsFilterStateProvider);
    final setFilter = ref.read(transactionsFilterStateProvider.notifier).set;
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final currencies = ref.watch(currenciesByCodeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          IconButton(
            icon: Icon(filter.showDeleted
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined),
            tooltip: filter.showDeleted ? 'Hide deleted' : 'Show deleted',
            onPressed: () =>
                setFilter(filter.copyWith(showDeleted: !filter.showDeleted)),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: TransactionsFilterBar(filter: filter, onChanged: setFilter),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addTransaction(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: ref.watch(transactionsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Failed to load: $e')),
            data: (all) {
              final visible = all.where(filter.matches).toList()
                ..sort(_newestFirst);
              if (visible.isEmpty) {
                return _EmptyState(
                  onClearFilters: filter.isEmpty
                      ? null
                      : () => setFilter(filter.cleared),
                );
              }
              return _TransactionsList(
                transactions: visible,
                accountsById: {for (final a in accounts) a.id: a},
                currenciesByCode: currencies,
              );
            },
          ),
    );
  }

  /// Same-day transactions usually share a date, so the latest entered wins.
  static int _newestFirst(Transaction a, Transaction b) {
    final byDate = b.date.compareTo(a.date);
    return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
  }
}

class _TransactionsList extends ConsumerWidget {
  final List<Transaction> transactions;
  final Map<AccountId, Account> accountsById;
  final Map<CurrencyCode, Currency> currenciesByCode;

  const _TransactionsList({
    required this.transactions,
    required this.accountsById,
    required this.currenciesByCode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Walk newest-first, emitting a header each time the month or day changes.
    final children = <Widget>[];
    DateTime? month;
    DateTime? day;
    for (final tx in transactions) {
      final txMonth = DateTime(tx.date.year, tx.date.month);
      final txDay = DateTime(tx.date.year, tx.date.month, tx.date.day);
      if (txMonth != month) children.add(_MonthHeader(month: txMonth));
      if (txDay != day) children.add(_DayHeader(date: tx.date));
      month = txMonth;
      day = txDay;
      children.add(TransactionRow(
        transaction: tx,
        accountsById: accountsById,
        currenciesByCode: currenciesByCode,
        onTap: () => openTransaction(context, tx),
        onEdit: () => editTransaction(context, tx),
        onDuplicate: () => duplicateTransaction(context, tx),
        onDelete: () => deleteTransaction(context, ref, tx),
        onRestore: () => restoreTransaction(ref, tx),
      ));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: children,
    );
  }
}

class _MonthHeader extends StatelessWidget {
  final DateTime month;

  const _MonthHeader({required this.month});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Text(
          DateFormat.yMMMM().format(month),
          style: Theme.of(context).textTheme.titleLarge,
        ),
      );
}

class _DayHeader extends StatelessWidget {
  final DateTime date;

  const _DayHeader({required this.date});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final day = DateTime(date.year, date.month, date.day);
    final String label;
    if (day == today) {
      label = 'Today';
    } else if (day == yesterday) {
      label = 'Yesterday';
    } else {
      label = DateFormat.yMMMMEEEEd().format(date);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  /// Null when no filters are set.
  final VoidCallback? onClearFilters;

  const _EmptyState({required this.onClearFilters});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFilters = onClearFilters != null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_long_outlined, size: 56),
            const SizedBox(height: 16),
            Text(
              hasFilters
                  ? 'No transactions match the current filters.'
                  : 'No transactions yet.',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              hasFilters
                  ? 'Adjust the chips above to see more.'
                  : 'Tap "Add" to record your first one.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (hasFilters) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onClearFilters,
                child: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
