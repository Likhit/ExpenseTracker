import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/leg.dart';
import '../../models/transaction.dart';

/// How transactions and their types are shown, shared by rows and details.
extension TransactionTypeDisplay on TransactionType {
  String get label => switch (this) {
        TransactionType.expense => 'Expense',
        TransactionType.income => 'Income',
        TransactionType.transfer => 'Transfer',
      };

  IconData get icon => switch (this) {
        TransactionType.expense => Icons.north_east,
        TransactionType.income => Icons.south_west,
        TransactionType.transfer => Icons.swap_horiz,
      };

  Color color(ThemeData theme) => switch (this) {
        TransactionType.expense => Colors.red,
        TransactionType.income => Colors.green,
        TransactionType.transfer => theme.colorScheme.primary,
      };

  /// Expense red, income green. Transfers only move money between the user's
  /// own accounts, so they're muted.
  Color amountColor(ThemeData theme) => switch (this) {
        TransactionType.expense => Colors.red.shade700,
        TransactionType.income => Colors.green.shade700,
        TransactionType.transfer => theme.colorScheme.onSurfaceVariant,
      };
}

extension TransactionDisplay on Transaction {
  /// The "asset side" leg: for expense/income, the one not on the built-in
  /// sink/source. For transfers, by convention, the outflow.
  Leg? get assetLeg {
    if (type == TransactionType.transfer) return outflowLeg ?? legs.firstOrNull;
    for (final l in legs) {
      if (l.accountId != Account.expenseId && l.accountId != Account.incomeId) {
        return l;
      }
    }
    return legs.firstOrNull;
  }

  Leg? get outflowLeg =>
      legs.where((l) => l.amount < Decimal.zero).firstOrNull;

  Leg? get inflowLeg => legs.where((l) => l.amount > Decimal.zero).firstOrNull;

  /// The description, else the category, else the type.
  String get title => description.isNotEmpty
      ? description
      : (assetLeg?.categoryPath?.value ?? type.label);
}
