import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/transaction.dart';
import '../providers/ledger_provider.dart';
import 'screens/expense_income_entry_screen.dart';
import 'screens/transaction_details_screen.dart';
import 'screens/transfer_entry_screen.dart';
import 'widgets/transaction_type_sheet.dart';

/// What the user can do with transactions, wherever they're listed.

Future<void> addTransaction(BuildContext context) async {
  final type = await pickTransactionType(context);
  if (type == null || !context.mounted) return;
  await _openEntry(context, type);
}

Future<void> addTransactionOfType(BuildContext context, TransactionType type) =>
    _openEntry(context, type);

Future<void> openTransaction(BuildContext context, Transaction tx) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TransactionDetailsScreen(id: tx.id),
    ));

Future<void> editTransaction(BuildContext context, Transaction tx) =>
    _openEntry(context, tx.type, existing: tx);

/// Opens a new entry prefilled from [tx], dated today.
Future<void> duplicateTransaction(BuildContext context, Transaction tx) async {
  final messenger = ScaffoldMessenger.of(context);
  final saved = await _openEntry(context, tx.type, template: tx);
  if (saved != null) {
    messenger.showSnackBar(const SnackBar(content: Text('Duplicate saved')));
  }
}

Future<void> deleteTransaction(
    BuildContext context, WidgetRef ref, Transaction tx) async {
  final ledger = ref.read(ledgerProvider.future);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete transaction?'),
      content: const Text('Soft-delete this transaction. You can restore it '
          'from "Show deleted" later.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete')),
      ],
    ),
  );
  if (confirmed != true) return;
  await (await ledger).delete(tx);
}

Future<void> restoreTransaction(WidgetRef ref, Transaction tx) async {
  final ledger = await ref.read(ledgerProvider.future);
  await ledger.save(tx.copyWith(deleted: false, updatedAt: DateTime.now()));
}

Future<Transaction?> _openEntry(
  BuildContext context,
  TransactionType type, {
  Transaction? existing,
  Transaction? template,
}) =>
    Navigator.of(context).push(MaterialPageRoute<Transaction>(
      builder: (_) => type == TransactionType.transfer
          ? TransferEntryScreen(existing: existing, template: template)
          : ExpenseIncomeEntryScreen(
              type: type, existing: existing, template: template),
      fullscreenDialog: true,
    ));
