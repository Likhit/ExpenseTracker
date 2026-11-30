import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';

/// How accounts and their types are shown, shared by lists and details.
extension AccountTypeDisplay on AccountType {
  String get label => switch (this) {
        AccountType.asset => 'Asset',
        AccountType.liability => 'Liability',
        AccountType.equity => 'Equity',
        AccountType.income => 'Income',
        AccountType.expense => 'Expense',
      };

  IconData get icon => switch (this) {
        AccountType.asset => Icons.account_balance_wallet_outlined,
        AccountType.liability => Icons.credit_card_outlined,
        AccountType.equity => Icons.savings_outlined,
        AccountType.income => Icons.south_west,
        AccountType.expense => Icons.north_east,
      };
}

extension AccountDisplay on Account {
  /// The Expense or Income account every ledger owns. Read-only to the user,
  /// and its balance is a running total rather than money held.
  bool get isBuiltin => id == Account.expenseId || id == Account.incomeId;

  /// What the balance of this account means.
  String get balanceLabel => switch (type) {
        AccountType.expense => 'Total expenses',
        AccountType.income => 'Total income',
        _ => 'Balance',
      };
}
