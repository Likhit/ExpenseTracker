import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/account.dart';
import '../models/ids.dart';
import '../providers/ledger_provider.dart';
import 'screens/account_details_screen.dart';
import 'widgets/account_edit_dialog.dart';

/// What the user can do with accounts, wherever they're listed.

Future<void> openAccount(BuildContext context, AccountId id) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AccountDetailsScreen(id: id),
    ));

Future<void> editAccount(BuildContext context, Account account) =>
    AccountEditDialog.show(context, existing: account);

Future<void> deleteAccount(
    BuildContext context, WidgetRef ref, Account account) async {
  final ledger = ref.read(ledgerProvider.future);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete account?'),
      content: Text('Soft-delete "${account.path}". You can restore it from '
          '"Show deleted" later.'),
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
  await (await ledger).delete(account);
}

Future<void> restoreAccount(WidgetRef ref, Account account) async {
  final ledger = await ref.read(ledgerProvider.future);
  await ledger.save(account.copyWith(deleted: false, updatedAt: DateTime.now()));
}
