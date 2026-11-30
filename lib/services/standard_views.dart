import '../models/account.dart';
import '../models/transaction.dart';
import 'ledger_service.dart';
import 'query/ledger_filter.dart';
import 'query/ledger_group.dart';

/// The views the app keeps fresh for screens that are always at hand. Reports,
/// which the user filters freely, query the journal instead.
enum StandardView {
  /// Balance per account and currency.
  balances,

  /// Income and expenses per month and currency.
  monthlyFlow,

  /// Income and expenses per week and currency.
  weeklyFlow;

  List<GroupDimension> get groupBy => switch (this) {
        balances => const [
            GroupDimension.byAccount(),
            GroupDimension.byCurrency(),
          ],
        monthlyFlow => const [
            GroupDimension.byTime(TimeBucket.month),
            GroupDimension.byTransactionType(),
          ],
        weeklyFlow => const [
            GroupDimension.byTime(TimeBucket.week),
            GroupDimension.byTransactionType(),
          ],
      };

  LedgerFilter get filter =>
      this == balances ? const LedgerFilter() : flowFilter;

  /// The user's side of income and expenses: income is positive, expenses
  /// negative, and transfers don't count.
  static const flowFilter = LedgerFilter(
    types: {TransactionType.income, TransactionType.expense},
    excludeAccounts: {Account.expenseId, Account.incomeId},
  );
}

/// Registers every [StandardView] on a newly opened [ledger].
Future<void> registerStandardViews(LedgerService ledger) async {
  for (final view in StandardView.values) {
    await ledger.register(
        name: view.name, filter: view.filter, groupBy: view.groupBy);
  }
}
