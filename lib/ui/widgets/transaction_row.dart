import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/currency.dart';
import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../format/money.dart';
import '../format/transaction_display.dart';

/// One row in the transactions list. Renders the type icon, a one-line
/// description (or category fallback), the user-side account path, and the
/// signed amount in its currency. Expense red, income green; transfers
/// render in the neutral on-surface color.
class TransactionRow extends StatelessWidget {
  final Transaction transaction;
  final Map<AccountId, Account> accountsById;
  final Map<CurrencyCode, Currency> currenciesByCode;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback onRestore;

  const TransactionRow({
    required this.transaction,
    required this.accountsById,
    required this.currenciesByCode,
    required this.onTap,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
    required this.onRestore,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTransfer = transaction.type == TransactionType.transfer;
    final assetLeg = transaction.assetLeg;
    final account = assetLeg == null ? null : accountsById[assetLeg.accountId];
    final currency = assetLeg == null
        ? null
        : currenciesByCode[assetLeg.currencyCode];

    final deleted = transaction.deleted;
    final titleStyle = deleted
        ? theme.textTheme.bodyLarge?.copyWith(
            decoration: TextDecoration.lineThrough,
            color: theme.colorScheme.onSurfaceVariant,
          )
        : theme.textTheme.bodyLarge;

    // Transfers span two user accounts, so show both sides ("From → To").
    // Expense/income only touch one asset account, so show just that path.
    final String? subtitleText;
    if (isTransfer) {
      final from = transaction.outflowLeg;
      final to = transaction.inflowLeg;
      final fromName = from == null ? '?' : accountsById[from.accountId]?.path;
      final toName = to == null ? '?' : accountsById[to.accountId]?.path;
      subtitleText = '${fromName ?? '?'} → ${toName ?? '?'}';
    } else {
      subtitleText = account?.path;
    }

    // Transfers are neither income nor expense — money just moves between the
    // user's own accounts — so render them unsigned and in a muted color.
    final amountText = assetLeg == null
        ? null
        : formatMoney(
            isTransfer ? assetLeg.amount.abs() : assetLeg.amount, currency);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: transaction.type.color(theme).withValues(alpha: 0.15),
        foregroundColor: transaction.type.color(theme),
        child: Icon(transaction.type.icon),
      ),
      title: Text(transaction.title,
          style: titleStyle, overflow: TextOverflow.ellipsis),
      subtitle: subtitleText == null ? null : Text(subtitleText),
      trailing: SizedBox(
        width: 140,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: amountText == null
                  ? const SizedBox.shrink()
                  : Text(
                      amountText,
                      textAlign: TextAlign.right,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: transaction.type.amountColor(theme),
                      ),
                    ),
            ),
            PopupMenuButton<_RowAction>(
              onSelected: (a) {
                switch (a) {
                  case _RowAction.edit:
                    onEdit();
                  case _RowAction.duplicate:
                    onDuplicate();
                  case _RowAction.delete:
                    onDelete();
                  case _RowAction.restore:
                    onRestore();
                }
              },
              itemBuilder: (_) => [
                if (!deleted)
                  const PopupMenuItem(
                    value: _RowAction.edit,
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
                    ),
                  ),
                if (!deleted)
                  const PopupMenuItem(
                    value: _RowAction.duplicate,
                    child: ListTile(
                      leading: Icon(Icons.copy_outlined),
                      title: Text('Duplicate'),
                    ),
                  ),
                if (!deleted)
                  const PopupMenuItem(
                    value: _RowAction.delete,
                    child: ListTile(
                      leading: Icon(Icons.delete_outline),
                      title: Text('Delete'),
                    ),
                  ),
                if (deleted)
                  const PopupMenuItem(
                    value: _RowAction.restore,
                    child: ListTile(
                      leading: Icon(Icons.restore),
                      title: Text('Restore'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      onTap: onTap,
    );
  }

}

enum _RowAction { edit, duplicate, delete, restore }
