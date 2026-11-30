import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/balances_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/transactions_filter_provider.dart';
import '../transaction_actions.dart';
import '../widgets/transaction_filter_bar.dart';
import '../widgets/transactions_list.dart';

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
                ..sort(newestFirst);
              if (visible.isEmpty) {
                return _EmptyState(
                  onClearFilters: filter.isEmpty
                      ? null
                      : () => setFilter(filter.cleared),
                );
              }
              return TransactionsList(
                transactions: visible,
                accountsById: {for (final a in accounts) a.id: a},
                currenciesByCode: currencies,
              );
            },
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
