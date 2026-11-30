import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../../providers/balances_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../services/app_settings.dart';
import '../../services/reports/balances.dart';
import '../account_actions.dart';
import '../format/account_display.dart';
import '../format/money.dart';
import '../format/transaction_display.dart';
import '../transaction_actions.dart';
import '../widgets/section_header.dart';
import '../widgets/transaction_row.dart';
import '../widgets/transactions_list.dart';

/// Dashboard: net worth, the current period's income and expenses, the accounts
/// holding the most, and the latest transactions. Currencies are never added
/// up or converted.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Home')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: const [
            _NetWorth(),
            _QuickAdd(),
            _PeriodCards(),
            _TopAccounts(),
            _RecentTransactions(),
          ],
        ),
      );
}

class _NetWorth extends ConsumerWidget {
  const _NetWorth();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final balances = ref.watch(balancesProvider);
    final accounts = ref.watch(accountsProvider);
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
            ? 'Good afternoon'
            : 'Good evening';

    final Widget worth;
    if (balances.error ?? accounts.error case final error?) {
      worth = Text('Failed to load: $error');
    } else if (balances.hasValue && accounts.hasValue) {
      final amounts =
          inDisplayOrder(netWorth(balances.value!, accounts.value!), first);
      worth = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (amounts.isEmpty)
            Text('Nothing recorded yet', style: theme.textTheme.titleLarge),
          for (final (i, MapEntry(:key, :value)) in amounts.indexed)
            Text(
              formatMoney(value, key, currencies),
              style: i == 0
                  ? theme.textTheme.headlineMedium
                  : theme.textTheme.titleLarge,
            ),
        ],
      );
    } else {
      worth = const LinearProgressIndicator();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(greeting, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Text(
            'Net worth',
            style: theme.textTheme.labelLarge
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          worth,
        ],
      ),
    );
  }
}

class _QuickAdd extends StatelessWidget {
  const _QuickAdd();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in TransactionType.values)
              FilledButton.tonalIcon(
                onPressed: () => addTransactionOfType(context, type),
                icon: Icon(type.icon),
                label: Text(type.label),
              ),
          ],
        ),
      );
}

class _PeriodCards extends ConsumerWidget {
  const _PeriodCards();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(periodFlowsProvider);
    final flows = async.value;
    if (flows == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: async.hasError
            ? Text('Failed to load: ${async.error}')
            : const LinearProgressIndicator(),
      );
    }
    final (:period, :current, :previous) = flows;
    final (title, versus) = switch (period) {
      DashboardPeriod.month => ('This month', 'last month'),
      DashboardPeriod.week => ('This week', 'last week'),
    };
    final cards = [
      _FlowCard(
        label: 'Income',
        current: current.income,
        previous: previous.income,
        versus: versus,
        color: (_) => TransactionType.income.amountColor(Theme.of(context)),
      ),
      _FlowCard(
        label: 'Expenses',
        current: current.expenses,
        previous: previous.expenses,
        spending: true,
        versus: versus,
        color: (_) => TransactionType.expense.amountColor(Theme.of(context)),
      ),
      _FlowCard(
        label: 'Net cash flow',
        current: current.net,
        previous: previous.net,
        versus: versus,
        color: (amount) => (amount < Decimal.zero
                ? TransactionType.expense
                : TransactionType.income)
            .amountColor(Theme.of(context)),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 560 ? 3 : 1;
              return Wrap(
                children: [
                  for (final card in cards)
                    SizedBox(
                        width: (box.maxWidth / columns).floorToDouble(),
                        child: card),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One figure per currency, each with its change from the previous period.
class _FlowCard extends ConsumerWidget {
  final String label;
  final Map<CurrencyCode, Decimal> current;
  final Map<CurrencyCode, Decimal> previous;
  final String versus;

  /// The amounts are negative and "more" means further below zero.
  final bool spending;
  final Color Function(Decimal) color;

  const _FlowCard({
    required this.label,
    required this.current,
    required this.previous,
    required this.versus,
    this.spending = false,
    required this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    // A currency only used last time still belongs here, as zero now.
    final shown = inDisplayOrder({
      for (final code in {...current.keys, ...previous.keys})
        code: current[code] ?? Decimal.zero,
    }, first);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            if (shown.isEmpty) Text('None', style: theme.textTheme.titleMedium),
            for (final MapEntry(:key, :value) in shown) ...[
              Text(
                formatMoney(value, key, currencies),
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: color(value)),
              ),
              Text(
                _comparison(
                  value - (previous[key] ?? Decimal.zero),
                  (amount) => formatMoney(amount, key, currencies),
                ),
                style: muted,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _comparison(Decimal change, String Function(Decimal) format) {
    if (change == Decimal.zero) return 'Same as $versus';
    // Spending more makes a negative amount smaller.
    final more = (change > Decimal.zero) != spending;
    return '${format(change.abs())} ${more ? 'more' : 'less'} than $versus';
  }
}

class _TopAccounts extends ConsumerWidget {
  const _TopAccounts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value;
    final balances = ref.watch(balancesProvider).value;
    final currencies = ref.watch(currenciesByCodeProvider);
    final first = ref.watch(defaultCurrencyProvider);
    if (accounts == null || balances == null) return const SizedBox.shrink();
    final top = topAccounts(balances, accounts, first);
    if (top.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Top accounts'),
        for (final account in top)
          ListTile(
            leading: Icon(account.type.icon),
            title: Text(account.path),
            trailing: Text(
              [
                for (final MapEntry(:key, :value)
                    in inDisplayOrder(balances[account.id]!, first))
                  formatMoney(value, key, currencies),
              ].join('\n'),
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            onTap: () => openAccount(context, account.id),
          ),
      ],
    );
  }
}

class _RecentTransactions extends ConsumerWidget {
  const _RecentTransactions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(transactionsProvider).value;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencies = ref.watch(currenciesByCodeProvider);
    if (all == null) return const SizedBox.shrink();
    final recent =
        (all.where((t) => !t.deleted).toList()..sort(newestFirst)).take(5);
    final accountsById = {for (final a in accounts) a.id: a};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Recent transactions'),
        if (recent.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Add your first transaction with the buttons above.'),
          ),
        for (final tx in recent)
          TransactionRow(
            transaction: tx,
            accountsById: accountsById,
            currenciesByCode: currencies,
            onTap: () => openTransaction(context, tx),
            onEdit: () => editTransaction(context, tx),
            onDuplicate: () => duplicateTransaction(context, tx),
            onDelete: () => deleteTransaction(context, ref, tx),
            onRestore: () => restoreTransaction(ref, tx),
          ),
      ],
    );
  }
}
