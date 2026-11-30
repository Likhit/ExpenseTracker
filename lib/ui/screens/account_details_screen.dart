import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../../providers/balances_provider.dart';
import '../../providers/ledger_provider.dart';
import '../account_actions.dart';
import '../format/account_display.dart';
import '../format/money.dart';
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
                  ? formatMoneyByCode(_shown(value), key)
                  : formatMoney(_shown(value), currencies[key]),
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

  /// Income is booked as a credit, so its total is negative in the ledger.
  Decimal _shown(Decimal amount) =>
      account.type == AccountType.income ? -amount : amount;
}

class _Body extends ConsumerWidget {
  final Account account;

  const _Body({required this.account});

  bool _touches(Transaction tx) =>
      !tx.deleted && tx.legs.any((l) => l.accountId == account.id);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencies = ref.watch(currenciesByCodeProvider);
    final header = [_Header(account: account), const Divider(height: 1)];

    Widget message(Widget child) => ListView(children: [
          ...header,
          Padding(
              padding: const EdgeInsets.all(32), child: Center(child: child)),
        ]);

    return ref.watch(transactionsProvider).when(
          loading: () => message(const CircularProgressIndicator()),
          error: (e, _) => message(Text('Failed to load: $e')),
          data: (all) {
            final txs = all.where(_touches).toList()..sort(newestFirst);
            if (txs.isEmpty) {
              return message(const Text('No transactions in this account.'));
            }
            return TransactionsList(
              header: header,
              transactions: txs,
              accountsById: {for (final a in accounts) a.id: a},
              currenciesByCode: currencies,
              // A built-in account only mirrors the user's own account, which
              // is the side worth showing.
              perspective: account.isBuiltin ? null : account.id,
            );
          },
        );
  }
}
