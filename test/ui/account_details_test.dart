import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/ui/screens/account_details_screen.dart';
import 'package:expense_tracker/ui/screens/accounts_screen.dart';
import 'package:expense_tracker/ui/screens/transaction_details_screen.dart';
import 'package:expense_tracker/ui/widgets/account_edit_dialog.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

final _now = DateTime(2026, 6, 1);
const _checking = AccountId('checking');

Leg _leg(String account, String amount, {String? category}) => Leg(
      accountId: AccountId(account),
      amount: Decimal.parse(amount),
      currencyCode: const CurrencyCode('USD'),
      categoryPath: category == null ? null : CategoryPath(category),
    );

Transaction _tx(String id, TransactionType type, List<Leg> legs) => Transaction(
    id: TransactionId(id),
    date: _now,
    description: id,
    type: type,
    legs: legs,
    createdAt: _now);

Future<void> _seed(LedgerService l) async {
  await l.save(Currency(
      id: const CurrencyId('USD'),
      code: const CurrencyCode('USD'),
      name: 'USD',
      type: CurrencyType.fiat,
      symbol: r'$',
      createdAt: _now));
  for (final (id, path) in [('checking', 'Chase::Checking'), ('cash', 'Cash')]) {
    await l.save(Account(
        id: AccountId(id),
        path: path,
        type: AccountType.asset,
        notes: id == 'checking' ? 'Joint' : null,
        createdAt: _now));
  }
  await l.save(_tx('Salary', TransactionType.income, [
    _leg(Account.incomeId.value, '-1000'),
    _leg('checking', '1000', category: 'Job'),
  ]));
  await l.save(_tx('Lunch', TransactionType.expense, [
    _leg('cash', '-20', category: 'Food'),
    _leg(Account.expenseId.value, '20'),
  ]));
  await l.save(_tx('Withdraw', TransactionType.transfer, [
    _leg('checking', '-100'),
    _leg('cash', '100'),
  ]));
}

Finder get _menu => find.descendant(
    of: find.byType(AppBar),
    matching: find.byWidgetPredicate((w) => w is PopupMenuButton));

void main() {
  Future<LedgerService> open(WidgetTester tester, AccountId id) =>
      pumpWithLedger(tester, AccountDetailsScreen(id: id), seed: _seed);

  testWidgets('shows the account, its balance and only its transactions',
      (tester) async {
    await open(tester, _checking);
    expect(find.text('Chase::Checking'), findsOneWidget);
    expect(find.text('Asset'), findsOneWidget);
    expect(find.text('Joint'), findsOneWidget);
    expect(find.text(r'$900.00'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Job'), findsOneWidget);
    expect(find.text('Lunch'), findsNothing);
  });

  testWidgets('transfers show the side that touched this account',
      (tester) async {
    await open(tester, _checking);
    expect(find.text(r'-$100.00'), findsOneWidget);
    expect(find.text('Chase::Checking → Cash'), findsOneWidget);
  });

  testWidgets('the receiving side of a transfer is positive', (tester) async {
    await open(tester, const AccountId('cash'));
    expect(find.text(r'$100.00'), findsOneWidget);
    expect(find.text(r'-$20.00'), findsOneWidget);
    expect(find.text(r'$80.00'), findsOneWidget);
  });

  testWidgets('built-in accounts are totals and read-only', (tester) async {
    await open(tester, Account.incomeId);
    expect(find.text('System account'), findsOneWidget);
    expect(find.text('Total income'), findsOneWidget);
    // Header and row, both positive.
    expect(find.text(r'$1,000.00'), findsNWidgets(2));
    expect(_menu, findsNothing);
  });

  testWidgets('stays current and can be deleted and restored', (tester) async {
    final ledger = await open(tester, _checking);
    await tester.runAsync(() => ledger.save(_tx('Rent', TransactionType.expense, [
          _leg('checking', '-400', category: 'Home'),
          _leg(Account.expenseId.value, '400'),
        ])));
    await drain(tester);
    expect(find.text(r'$500.00'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);

    await tester.tap(_menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await drain(tester);
    expect(find.text('This account is deleted.'), findsOneWidget);
    expect(_menu, findsNothing);

    await tester.tap(find.text('Restore'));
    await drain(tester);
    expect(find.text('This account is deleted.'), findsNothing);
  });

  testWidgets('edit opens the account form', (tester) async {
    await open(tester, _checking);
    await tester.tap(_menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountEditDialog), findsOneWidget);
  });

  testWidgets('a transaction opens its details', (tester) async {
    await open(tester, _checking);
    await tester.tap(find.text('Salary'));
    await drain(tester);
    expect(find.byType(TransactionDetailsScreen), findsOneWidget);
  });

  testWidgets('an unused account says so', (tester) async {
    await pumpWithLedger(tester, const AccountDetailsScreen(id: _checking),
        seed: (l) => l.save(Account(
            id: _checking,
            path: 'Checking',
            type: AccountType.asset,
            createdAt: _now)));
    expect(find.text('No transactions in this account.'), findsOneWidget);
  });

  testWidgets('the accounts list opens details and frames built-ins as totals',
      (tester) async {
    await pumpWithLedger(tester, const AccountsScreen(), seed: _seed);
    expect(find.text('Total income'), findsOneWidget);
    expect(find.text(r'$1,000.00'), findsOneWidget);
    await tester.tap(find.text('Checking'));
    await drain(tester);
    expect(find.byType(AccountDetailsScreen), findsOneWidget);
  });

  group('balance history', () {
    Future<LineChart> openHistory(WidgetTester tester, AccountId id) async {
      await open(tester, id);
      await tester.tap(find.text('Balance history'));
      await drain(tester);
      return tester.widget(find.byType(LineChart));
    }

    testWidgets('plots the running balance and follows changes',
        (tester) async {
      final ledger = await open(tester, _checking);
      await tester.tap(find.text('Balance history'));
      await drain(tester);
      List<double> values() => [
            for (final s in tester
                .widget<LineChart>(find.byType(LineChart))
                .data
                .lineBarsData
                .single
                .spots)
              s.y,
          ];
      // Both transactions fall on one day; the line is held up to today.
      expect(values().toSet(), {900.0});
      expect(find.text('USD'), findsOneWidget);

      await tester.runAsync(() => ledger.save(_tx('Old', TransactionType.income, [
            _leg(Account.incomeId.value, '-50'),
            _leg('checking', '50'),
          ]).copyWith(date: DateTime(2026, 5, 1))));
      await drain(tester);
      expect(values().take(2), [50.0, 950.0]);
    });

    testWidgets('income counts up', (tester) async {
      final chart = await openHistory(tester, Account.incomeId);
      expect(chart.data.lineBarsData.single.spots.last.y, 1000);
    });

    testWidgets('an unused account has no chart', (tester) async {
      await pumpWithLedger(tester, const AccountDetailsScreen(id: _checking),
          seed: (l) => l.save(Account(
              id: _checking,
              path: 'Checking',
              type: AccountType.asset,
              createdAt: _now)));
      await tester.tap(find.text('Balance history'));
      await drain(tester);
      expect(find.byType(LineChart), findsNothing);
      expect(find.text('No transactions in this account.'), findsOneWidget);
    });
  });
}
