import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../../providers/balances_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../services/query/ledger_filter.dart';
import '../../services/query/ledger_group.dart';
import '../../services/query/ledger_query.dart';
import '../../services/reports/running_totals.dart';
import '../account_actions.dart';
import '../format/account_display.dart';
import '../format/money.dart';
import '../widgets/charts/time_line_chart.dart';
import '../widgets/transactions_list.dart';

/// One account: what it holds and the transactions that touched it. Kept
/// current while it's open. The built-in accounts are read-only.
class AccountDetailsScreen extends ConsumerWidget {
  final AccountId id;

  const AccountDetailsScreen({required this.id, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(accountsProvider);
    final account = async.value?.where((a) => a.id == id).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(account?.displayName ?? 'Account'),
        actions: [
          if (account != null && !account.isBuiltin && !account.deleted)
            PopupMenuButton<VoidCallback>(
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => editAccount(context, account),
                  child: const ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Edit'),
                  ),
                ),
                PopupMenuItem(
                  value: () => deleteAccount(context, ref, account),
                  child: const ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Delete'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: account != null
          ? _Body(account: account)
          : Center(
              child: switch (async) {
                AsyncError(:final error) => Text('Failed to load: $error'),
                AsyncData() => const Text('This account no longer exists.'),
                _ => const CircularProgressIndicator(),
              },
            ),
    );
  }
}

class _Header extends ConsumerWidget {
  final Account account;

  const _Header({required this.account});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final balances = ref.watch(balancesProvider).value?[account.id] ?? const {};
    final currencies = ref.watch(currenciesByCodeProvider);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(account.type.icon),
              const SizedBox(width: 8),
              Expanded(
                child: Text(account.path, style: theme.textTheme.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            account.isBuiltin
                ? 'System account'
                : [
                    account.type.label,
                    if (account.isVirtual) 'virtual',
                  ].join(' · '),
            style: muted,
          ),
          if (account.notes case final notes?) Text(notes, style: muted),
          const SizedBox(height: 12),
          Text(account.balanceLabel, style: muted),
          if (balances.isEmpty)
            Text('No transactions yet', style: theme.textTheme.titleMedium),
          for (final MapEntry(:key, :value) in balances.entries)
            Text(
              currencies[key] == null
                  ? formatMoneyByCode(_shown(account, value), key)
                  : formatMoney(_shown(account, value), currencies[key]),
              style: theme.textTheme.headlineSmall,
            ),
          if (account.deleted)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  const Expanded(child: Text('This account is deleted.')),
                  OutlinedButton(
                    onPressed: () => restoreAccount(ref, account),
                    child: const Text('Restore'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  final Account account;

  const _Body({required this.account});

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Account get _account => widget.account;

  bool _touches(Transaction tx) =>
      !tx.deleted && tx.legs.any((l) => l.accountId == _account.id);

  @override
  Widget build(BuildContext context) {
    // The header and tabs scroll away with the content: with many currencies
    // they can be taller than a phone.
    final header = [
      _Header(account: _account),
      TabBar(
        controller: _tabs,
        tabs: const [Tab(text: 'Transactions'), Tab(text: 'Balance history')],
      ),
    ];
    return _tabs.index == 0 ? _transactions(header) : _history(header);
  }

  Widget _message(List<Widget> header, Widget child) => ListView(children: [
        ...header,
        Padding(padding: const EdgeInsets.all(32), child: Center(child: child)),
      ]);

  Widget _transactions(List<Widget> header) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencies = ref.watch(currenciesByCodeProvider);
    return ref.watch(transactionsProvider).when(
          loading: () => _message(header, const CircularProgressIndicator()),
          error: (e, _) => _message(header, Text('Failed to load: $e')),
          data: (all) {
            final txs = all.where(_touches).toList()..sort(newestFirst);
            if (txs.isEmpty) {
              return _message(
                  header, const Text('No transactions in this account.'));
            }
            return TransactionsList(
              header: header,
              transactions: txs,
              accountsById: {for (final a in accounts) a.id: a},
              currenciesByCode: currencies,
              // A built-in account only mirrors the user's own account, which
              // is the side worth showing.
              perspective: _account.isBuiltin ? null : _account.id,
            );
          },
        );
  }

  Widget _history(List<Widget> header) {
    final theme = Theme.of(context);
    final currencies = ref.watch(currenciesByCodeProvider);
    final query = LedgerQuery(
      filter: LedgerFilter(accounts: {_account.id}),
      groupBy: const [GroupDimension.byTime(TimeBucket.day)],
    );
    return ref.watch(ledgerQueryProvider(query)).when(
          loading: () => _message(header, const CircularProgressIndicator()),
          error: (e, _) => _message(header, Text('Failed to load: $e')),
          data: (result) {
            final series = runningTotals(result);
            if (series.isEmpty) {
              return _message(
                  header, const Text('No transactions in this account.'));
            }
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                ...header,
                for (final MapEntry(key: code, value: points)
                    in series.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child:
                        Text(code.value, style: theme.textTheme.titleSmall),
                  ),
                  Container(
                    height: 240,
                    padding: const EdgeInsets.only(left: 8, right: 24),
                    child: TimeLineChart(
                      points: [
                        for (final p in points)
                          SeriesPoint(p.date, _shown(_account, p.value)),
                      ],
                      format: (v) => currencies[code] == null
                          ? formatMoneyByCode(v, code)
                          : formatMoney(v, currencies[code]),
                    ),
                  ),
                ],
              ],
            );
          },
        );
  }
}

/// Income is booked as a credit, so its total is negative in the ledger.
Decimal _shown(Account account, Decimal amount) =>
    account.type == AccountType.income ? -amount : amount;
