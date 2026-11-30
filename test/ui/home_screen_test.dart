import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/app_settings.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/settings_store.dart';
import 'package:expense_tracker/ui/screens/account_details_screen.dart';
import 'package:expense_tracker/ui/screens/expense_income_entry_screen.dart';
import 'package:expense_tracker/ui/screens/home_screen.dart';
import 'package:expense_tracker/ui/screens/transaction_details_screen.dart';
import 'package:expense_tracker/ui/screens/transfer_entry_screen.dart';
import 'package:expense_tracker/ui/widgets/transaction_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

final _now = DateTime.now();
final _lastMonth = DateTime(_now.year, _now.month - 1, 15);

Leg _leg(String account, int amount, String currency) => Leg(
      accountId: AccountId(account),
      amount: Decimal.fromInt(amount),
      currencyCode: CurrencyCode(currency),
    );

Transaction _tx(String id, DateTime date, int amount,
        {String account = 'cash', String currency = 'USD'}) =>
    Transaction(
      id: TransactionId(id),
      date: date,
      description: id,
      type: amount < 0 ? TransactionType.expense : TransactionType.income,
      legs: [
        _leg(account, amount, currency),
        _leg((amount < 0 ? Account.expenseId : Account.incomeId).value, -amount,
            currency),
      ],
      createdAt: date,
    );

Future<void> _seedBasics(LedgerService l) async {
  for (final (code, symbol) in [('USD', r'$'), ('EUR', '€')]) {
    await l.save(Currency(
        id: CurrencyId(code),
        code: CurrencyCode(code),
        name: code,
        type: CurrencyType.fiat,
        symbol: symbol,
        createdAt: _now));
  }
  for (final (id, type) in [
    ('cash', AccountType.asset),
    ('bank', AccountType.asset),
    ('card', AccountType.liability),
  ]) {
    await l.save(Account(
        id: AccountId(id), path: id, type: type, createdAt: _now));
  }
}

Future<void> _seed(LedgerService l) async {
  await _seedBasics(l);
  await l.save(_tx('old pay', _lastMonth, 1000));
  await l.save(_tx('old food', _lastMonth, -300));
  await l.save(_tx('pay', _now, 1200));
  await l.save(_tx('food', _now, -100));
  await l.save(_tx('flight', _now, -40, account: 'card'));
  await l.save(_tx('euros', _now, 7, account: 'bank', currency: 'EUR'));
}

Finder _card(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Card));

Finder _inCard(String label, String text) =>
    find.descendant(of: _card(label), matching: find.text(text));

void main() {
  Future<LedgerService> open(WidgetTester tester,
      {AppSettings settings = const AppSettings(defaultCurrencyCode: 'USD'),
      Size size = const Size(800, 1600),
      Future<void> Function(LedgerService) seed = _seed}) async {
    late final SettingsStore store;
    await tester
        .runAsync(() async => store = await memorySettingsStore(settings));
    final ledger = await pumpWithLedger(tester, const HomeScreen(),
        seed: seed, settingsStore: store, size: size);
    await drain(tester);
    return ledger;
  }

  testWidgets('net worth per currency, the default one first', (tester) async {
    await open(tester);
    final usd = tester.getTopLeft(find.text(r'$1,760.00')).dy;
    final eur = tester.getTopLeft(find.text('€7.00').first).dy;
    expect(usd, lessThan(eur));
  });

  testWidgets('cards compare this month with last month', (tester) async {
    await open(tester);
    expect(find.text('This month'), findsOneWidget);
    expect(_inCard('Income', r'$1,200.00'), findsOneWidget);
    expect(_inCard('Income', r'$200.00 more than last month'), findsOneWidget);
    expect(_inCard('Income', '€7.00'), findsOneWidget);
    expect(_inCard('Expenses', r'-$140.00'), findsOneWidget);
    expect(_inCard('Expenses', r'$160.00 less than last month'), findsOneWidget);
    expect(_inCard('Net cash flow', r'$1,060.00'), findsOneWidget);
    expect(_inCard('Net cash flow', r'$360.00 more than last month'), findsOneWidget);
  });

  testWidgets('cards follow the weekly setting', (tester) async {
    await open(
      tester,
      settings: const AppSettings(dashboardPeriod: DashboardPeriod.week),
      seed: (l) async {
        await _seedBasics(l);
        await l.save(_tx('pay', _now, 50));
        await l.save(_tx('before',
            DateTime(_now.year, _now.month, _now.day - 7), 20));
      },
    );
    expect(find.text('This week'), findsOneWidget);
    expect(_inCard('Income', r'$50.00'), findsOneWidget);
    expect(_inCard('Income', r'$30.00 more than last week'), findsOneWidget);
  });

  testWidgets('everything follows a new transaction', (tester) async {
    final ledger = await open(tester);
    await tester.runAsync(() => ledger.save(_tx('bonus', _now, 5)));
    await drain(tester);
    expect(find.text(r'$1,765.00'), findsOneWidget);
    expect(_inCard('Income', r'$1,205.00'), findsOneWidget);
    expect(find.text('bonus'), findsOneWidget);
  });

  testWidgets('top accounts lists assets and opens them', (tester) async {
    await open(tester);
    final cash = find.widgetWithText(ListTile, 'cash');
    expect(find.widgetWithText(ListTile, r'$1,800.00'), findsOneWidget);
    await tester.ensureVisible(cash.first);
    await tester.tap(cash.first);
    await drain(tester);
    expect(find.byType(AccountDetailsScreen), findsOneWidget);
  });

  testWidgets('shows the five latest transactions', (tester) async {
    await open(tester);
    expect(find.byType(TransactionRow), findsNWidgets(5));
    expect(find.text('old food'), findsOneWidget);
    expect(find.text('old pay'), findsNothing);
    await tester.tap(find.text('flight'));
    await drain(tester);
    expect(find.byType(TransactionDetailsScreen), findsOneWidget);
  });

  testWidgets('quick add opens the right form', (tester) async {
    await open(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Expense'));
    await drain(tester);
    expect(find.byType(ExpenseIncomeEntryScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ExpenseIncomeEntryScreen))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Transfer'));
    await drain(tester);
    expect(find.byType(TransferEntryScreen), findsOneWidget);
  });

  testWidgets('an empty ledger explains itself on a small phone',
      (tester) async {
    await open(tester, size: const Size(320, 900), seed: (_) async {});
    expect(find.text('Nothing recorded yet'), findsOneWidget);
    expect(find.text('None'), findsNWidgets(3));
    expect(find.text('Add your first transaction with the buttons above.'),
        findsOneWidget);
  });
}
