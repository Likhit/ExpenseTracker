import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/currency.dart';
import '../../models/ids.dart';
import '../../models/leg.dart';
import '../../models/line_id.dart';
import '../../models/transaction.dart';
import '../../providers/balances_provider.dart';
import '../../providers/ledger_provider.dart';
import '../format/conflict_fields.dart';
import '../format/money.dart';
import '../format/transaction_display.dart';
import '../transaction_actions.dart';

/// Everything about one transaction, kept current while it's open. Deleted
/// transactions can be viewed and restored, but not edited.
class TransactionDetailsScreen extends ConsumerWidget {
  final TransactionId id;

  const TransactionDetailsScreen({required this.id, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(transactionsProvider);
    final tx = async.value?.where((t) => t.id == id).firstOrNull;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencies = ref.watch(currenciesByCodeProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(tx?.type.label ?? 'Transaction'),
        actions: [
          if (tx != null && !tx.deleted) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit',
              onPressed: () => editTransaction(context, tx),
            ),
            IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: 'Duplicate',
              onPressed: () => duplicateTransaction(context, tx),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
              onPressed: () => deleteTransaction(context, ref, tx),
            ),
          ],
        ],
      ),
      body: tx != null
          ? _Details(
              tx: tx,
              accounts: {for (final a in accounts) a.id: a},
              currencies: currencies,
              onRestore: () => restoreTransaction(ref, tx),
            )
          : Center(
              child: switch (async) {
                AsyncError(:final error) => Text('Failed to load: $error'),
                AsyncData() => const Text('This transaction no longer exists.'),
                _ => const CircularProgressIndicator(),
              },
            ),
    );
  }
}

class _Details extends StatelessWidget {
  final Transaction tx;
  final Map<AccountId, Account> accounts;
  final Map<CurrencyCode, Currency> currencies;
  final VoidCallback onRestore;

  const _Details({
    required this.tx,
    required this.accounts,
    required this.currencies,
    required this.onRestore,
  });

  String _account(Leg leg) =>
      accounts[leg.accountId]?.path ?? leg.accountId.value;

  String _money(Leg leg, {bool unsigned = false}) {
    final amount = unsigned ? leg.amount.abs() : leg.amount;
    final currency = currencies[leg.currencyCode];
    return currency == null
        ? formatMoneyByCode(amount, leg.currencyCode)
        : formatMoney(amount, currency);
  }

  /// One amount, or both sides of a cross-currency transfer.
  String _headline(Leg asset) {
    final from = tx.outflowLeg;
    final to = tx.inflowLeg;
    if (tx.type != TransactionType.transfer || from == null || to == null) {
      return _money(asset);
    }
    final sent = _money(from, unsigned: true);
    return from.currencyCode == to.currencyCode
        ? sent
        : '$sent → ${_money(to)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final asset = tx.assetLeg;
    final isTransfer = tx.type == TransactionType.transfer;
    final from = tx.outflowLeg;
    final to = tx.inflowLeg;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (tx.deleted)
          MaterialBanner(
            content: const Text('This transaction is deleted.'),
            leading: const Icon(Icons.delete_outline),
            actions: [
              TextButton(onPressed: onRestore, child: const Text('Restore')),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: Column(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: tx.type.color(theme).withValues(alpha: 0.15),
                foregroundColor: tx.type.color(theme),
                child: Icon(tx.type.icon),
              ),
              const SizedBox(height: 12),
              if (asset != null)
                Text(
                  _headline(asset),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: tx.type.amountColor(theme),
                    decoration:
                        tx.deleted ? TextDecoration.lineThrough : null,
                  ),
                ),
              const SizedBox(height: 4),
              Text(tx.title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium),
            ],
          ),
        ),
        _Field(
          icon: Icons.event_outlined,
          label: 'Date',
          value: DateFormat.yMMMMEEEEd().format(tx.date),
        ),
        if (asset?.categoryPath case final category?)
          _Field(
            icon: Icons.label_outline,
            label: 'Category',
            value: category.value,
          ),
        if (isTransfer && from != null && to != null) ...[
          _Field(
            icon: Icons.logout,
            label: 'From account',
            value: _account(from),
          ),
          _Field(
            icon: Icons.login,
            label: 'To account',
            value: _account(to),
          ),
        ] else if (asset != null)
          _Field(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Account',
            value: _account(asset),
          ),
        if (tx.metadata?['exchangeRate'] != null)
          _Field(
            icon: Icons.currency_exchange_outlined,
            label: 'Exchange rate',
            value: exchangeRateText(tx.metadata),
          ),
        const Divider(),
        const _Heading('Entries'),
        for (final leg in tx.legs)
          ListTile(
            title: Text(_account(leg)),
            subtitle: leg.categoryPath == null
                ? null
                : Text(leg.categoryPath!.value),
            trailing: Text(_money(leg), style: theme.textTheme.titleMedium),
          ),
        const Divider(),
        ExpansionTile(
          title: const Text('Debug'),
          children: [
            _DebugRow('id', tx.id.value),
            _DebugRow('lineId', _line(tx.lineId)),
            _DebugRow('prev', _line(tx.prev)),
            _DebugRow('createdAt', tx.createdAt.toIso8601String()),
            _DebugRow('updatedAt', tx.updatedAt?.toIso8601String() ?? '—'),
          ],
        ),
      ],
    );
  }

  static String _line(LineId? line) => switch (line) {
        Of(:final value) => value,
        First() => 'first',
        null => '—',
      };
}

class _Field extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _Field({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(value),
        subtitle: Text(label),
      );
}

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.labelLarge
            ?.copyWith(color: theme.colorScheme.primary),
      ),
    );
  }
}

class _DebugRow extends StatelessWidget {
  final String name;
  final String value;

  const _DebugRow(this.name, this.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      title: Text(name, style: theme.textTheme.labelSmall),
      subtitle: SelectableText(
        value,
        style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
      ),
    );
  }
}
