import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/providers/transactions_filter_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show DateTimeRange;

void main() {
  Transaction tx({DateTime? date, String category = 'Food::Snacks'}) =>
      Transaction(
        id: const TransactionId('t'),
        date: date ?? DateTime(2026, 6, 15),
        description: '',
        type: TransactionType.expense,
        legs: [
          Leg(
            accountId: const AccountId('chase'),
            amount: Decimal.parse('-1'),
            currencyCode: const CurrencyCode('USD'),
            categoryPath: CategoryPath(category),
          ),
          Leg(
            accountId: Account.expenseId,
            amount: Decimal.one,
            currencyCode: const CurrencyCode('USD'),
          ),
        ],
        createdAt: DateTime(2026, 6, 15),
      );

  test('date range covers whole days at both ends', () {
    final filter = TransactionsFilter(
        dateRange: DateTimeRange(
            start: DateTime(2026, 6, 10), end: DateTime(2026, 6, 12)));
    for (final (date, want) in [
      (DateTime(2026, 6, 9, 23, 59, 59, 999), false),
      (DateTime(2026, 6, 10), true),
      (DateTime(2026, 6, 12, 23, 59, 59, 999), true),
      (DateTime(2026, 6, 13), false),
    ]) {
      expect(filter.matches(tx(date: date)), want, reason: '$date');
    }
  });

  test('constraints combine, and categories match whole segments', () {
    const food = TransactionsFilter(categories: {CategoryPath('Food')});
    expect(food.matches(tx()), isTrue);
    expect(food.matches(tx(category: 'Foodie')), isFalse);
    expect(
        food.copyWith(accounts: {const AccountId('cash')}).matches(tx()),
        isFalse);
    expect(
        food.copyWith(types: {TransactionType.income}).matches(tx()), isFalse);
  });

  test('showDeleted is not a constraint and survives clearing', () {
    final deleted = tx().copyWith(deleted: true);
    expect(const TransactionsFilter().matches(deleted), isFalse);
    const shown = TransactionsFilter(showDeleted: true);
    expect(shown.matches(deleted), isTrue);
    expect(shown.isEmpty, isTrue);
    final cleared =
        shown.copyWith(types: {TransactionType.income}).cleared;
    expect(cleared.isEmpty, isTrue);
    expect(cleared.showDeleted, isTrue);
  });
}
