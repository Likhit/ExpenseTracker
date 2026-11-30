import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/ui/screens/expense_income_entry_screen.dart';
import 'package:expense_tracker/ui/screens/transaction_details_screen.dart';
import 'package:expense_tracker/ui/screens/transactions_screen.dart';
import 'package:expense_tracker/ui/screens/transfer_entry_screen.dart';
import 'package:expense_tracker/ui/widgets/app_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

final _now = DateTime(2026, 6, 1);

Account _account(String id, String path) => Account(
    id: AccountId(id), path: path, type: AccountType.asset, createdAt: _now);

Currency _currency(String code, String symbol) => Currency(
    id: CurrencyId(code),
    code: CurrencyCode(code),
    name: code,
    type: CurrencyType.fiat,
    symbol: symbol,
    createdAt: _now);

Leg _leg(String account, String amount,
        {String currency = 'USD', String? category}) =>
    Leg(
      accountId: AccountId(account),
      amount: Decimal.parse(amount),
      currencyCode: CurrencyCode(currency),
      categoryPath: category == null ? null : CategoryPath(category),
    );

Transaction _expense({String id = 'e', String description = 'Lunch', DateTime? date}) =>
    Transaction(
      id: TransactionId(id),
      date: date ?? _now,
      description: description,
      type: TransactionType.expense,
      legs: [
        _leg('chase', '-20', category: 'Food::Snacks'),
        _leg(Account.expenseId.value, '20'),
      ],
      createdAt: _now,
    );

Transaction _transfer({bool cross = false}) => Transaction(
      id: const TransactionId('t'),
      date: _now,
      description: 'Move',
      type: TransactionType.transfer,
      legs: [
        _leg('chase', '-100'),
        _leg('cash', cross ? '90' : '100', currency: cross ? 'EUR' : 'USD'),
      ],
      metadata: cross
          ? {
              'exchangeRate': {'from': 'USD', 'to': 'EUR', 'rate': '0.9'}
            }
          : null,
      createdAt: _now,
    );

Future<void> _seed(LedgerService l, List<Transaction> txs) async {
  await l.save(_currency('USD', r'$'));
  await l.save(_currency('EUR', '€'));
  await l.save(_account('chase', 'Chase::Checking'));
  await l.save(_account('cash', 'Cash'));
  await l.save(Category(
      id: const CategoryId('c'),
      path: const CategoryPath('Food::Snacks'),
      parentType: TransactionType.expense,
      createdAt: _now));
  for (final tx in txs) {
    await l.save(tx);
  }
}

Future<LedgerService> _open(WidgetTester tester, Transaction tx) =>
    pumpWithLedger(tester, TransactionDetailsScreen(id: tx.id),
        seed: (l) => _seed(l, [tx]));

Future<List<Transaction>> _all(WidgetTester tester, LedgerService l) async =>
    (await tester.runAsync(l.transactions.getAll))!;

Future<void> _settle(WidgetTester tester) async {
  await drain(tester);
  await drain(tester);
}

void main() {
  group('details', () {
    testWidgets('shows an expense with all its entries', (tester) async {
      await _open(tester, _expense());
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Monday, June 1, 2026'), findsOneWidget);
      // Once as a field, once on its entry.
      expect(find.text('Food::Snacks'), findsNWidgets(2));
      expect(find.text('Chase::Checking'), findsNWidgets(2));
      expect(find.text('Expense'), findsNWidgets(2)); // title + built-in entry
      expect(find.text(r'-$20.00'), findsNWidgets(2));
      expect(find.text(r'$20.00'), findsOneWidget);
      expect(find.text('Exchange rate'), findsNothing);
    });

    testWidgets('shows both sides and the rate of a cross-currency transfer',
        (tester) async {
      await _open(tester, _transfer(cross: true));
      expect(find.text(r'$100.00 → €90.00'), findsOneWidget);
      expect(find.text('1 USD = 0.9 EUR'), findsOneWidget);
      expect(find.text('From account'), findsOneWidget);
      expect(find.text('To account'), findsOneWidget);
    });

    testWidgets('chain metadata is tucked into a Debug section',
        (tester) async {
      final ledger = await _open(tester, _expense());
      final saved = (await _all(tester, ledger)).single;
      expect(find.text('lineId'), findsNothing);
      await tester.ensureVisible(find.text('Debug'));
      await tester.tap(find.text('Debug'));
      await tester.pumpAndSettle();
      expect(find.text(saved.lineId!.toJson()['value'] as String),
          findsOneWidget);
      expect(find.text('first'), findsOneWidget); // prev
    });

    testWidgets('an edit shows up when coming back', (tester) async {
      await _open(tester, _expense());
      await tester.tap(find.byTooltip('Edit'));
      await _settle(tester);
      expect(find.text('Edit expense'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'Lunch'), 'Dinner');
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(find.byType(ExpenseIncomeEntryScreen), findsNothing);
      expect(find.text('Dinner'), findsOneWidget);
    });

    testWidgets('delete, then restore', (tester) async {
      final ledger = await _open(tester, _expense());
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await _settle(tester);
      expect(find.text('This transaction is deleted.'), findsOneWidget);
      expect(find.byTooltip('Edit'), findsNothing);

      await tester.tap(find.text('Restore'));
      await _settle(tester);
      expect(find.text('This transaction is deleted.'), findsNothing);
      expect((await _all(tester, ledger)).single.deleted, isFalse);
    });

    testWidgets('cancelling a delete changes nothing', (tester) async {
      final ledger = await _open(tester, _expense());
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect((await _all(tester, ledger)).single.deleted, isFalse);
    });

    testWidgets('an unknown transaction is explained', (tester) async {
      await pumpWithLedger(tester,
          const TransactionDetailsScreen(id: TransactionId('missing')));
      expect(find.text('This transaction no longer exists.'), findsOneWidget);
    });

    testWidgets('fits a phone', (tester) async {
      await pumpWithLedger(
        tester,
        const TransactionDetailsScreen(id: TransactionId('t')),
        size: const Size(360, 740),
        seed: (l) => _seed(l, [_transfer(cross: true)]),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('duplicate', () {
    testWidgets('an expense becomes a new one dated today', (tester) async {
      final ledger = await _open(tester, _expense());
      await tester.tap(find.byTooltip('Duplicate'));
      await _settle(tester);
      expect(find.text('New expense'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await _settle(tester);

      final all = await _all(tester, ledger);
      expect(all, hasLength(2));
      final original = all.firstWhere((t) => t.id.value == 'e');
      final copy = all.firstWhere((t) => t.id.value != 'e');
      expect(copy.legs, original.legs);
      expect(copy.description, 'Lunch');
      expect(copy.updatedAt, isNull);
      expect(DateUtils.isSameDay(copy.date, DateTime.now()), isTrue);
      expect(original.date, _now);
      expect(find.text('Duplicate saved'), findsOneWidget);
    });

    testWidgets('a cross-currency transfer keeps both amounts and the rate',
        (tester) async {
      final ledger = await _open(tester, _transfer(cross: true));
      await tester.tap(find.byTooltip('Duplicate'));
      await _settle(tester);
      expect(find.text('New transfer'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await _settle(tester);
      final copy = (await _all(tester, ledger))
          .firstWhere((t) => t.id.value != 't');
      expect(copy.legs, _transfer(cross: true).legs);
      expect(copy.metadata, _transfer(cross: true).metadata);
    });

    testWidgets('backing out saves nothing', (tester) async {
      final ledger = await _open(tester, _transfer());
      await tester.tap(find.byTooltip('Duplicate'));
      await _settle(tester);
      expect(find.byType(TransferEntryScreen), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await _settle(tester);
      expect(await _all(tester, ledger), hasLength(1));
      expect(find.text('Duplicate saved'), findsNothing);
    });

    testWidgets('a deleted account has to be picked again', (tester) async {
      final ledger = await pumpWithLedger(
        tester,
        TransactionDetailsScreen(id: _expense().id),
        seed: (l) async {
          await _seed(l, [_expense()]);
          await l.delete(_account('chase', 'Chase::Checking'));
        },
      );
      await tester.tap(find.byTooltip('Duplicate'));
      await _settle(tester);
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(find.text('Pick a source account'), findsOneWidget);
      expect(await _all(tester, ledger), hasLength(1));
    });
  });

  group('list', () {
    testWidgets('a row opens details, its menu duplicates', (tester) async {
      await pumpWithLedger(tester, const TransactionsScreen(),
          seed: (l) => _seed(l, [_expense()]));
      await tester.tap(find.text('Lunch'));
      await _settle(tester);
      expect(find.byType(TransactionDetailsScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await _settle(tester);

      await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duplicate'));
      await _settle(tester);
      expect(find.text('New expense'), findsOneWidget);
    });

    testWidgets('deleted rows open details too', (tester) async {
      await pumpWithLedger(tester, const TransactionsScreen(),
          seed: (l) async {
        await _seed(l, [_expense()]);
        await l.delete(_expense());
      });
      await tester.tap(find.byTooltip('Show deleted'));
      await _settle(tester);
      await tester.tap(find.text('Lunch'));
      await _settle(tester);
      expect(find.text('Restore'), findsOneWidget);
    });

    testWidgets('has one header per month and per day', (tester) async {
      await pumpWithLedger(tester, const TransactionsScreen(),
          seed: (l) => _seed(l, [
                _expense(id: 'a', date: DateTime(2026, 5, 31)),
                _expense(id: 'b', date: DateTime(2026, 6, 1)),
                _expense(id: 'c', date: DateTime(2026, 6, 1, 12)),
                _expense(id: 'd', date: DateTime(2026, 6, 2)),
              ]));
      expect(find.text('June 2026'), findsOneWidget);
      expect(find.text('May 2026'), findsOneWidget);
      expect(find.text('Monday, June 1, 2026'), findsOneWidget);
    });

    testWidgets('the filter survives switching destinations; Clear resets it',
        (tester) async {
      await pumpWithLedger(tester, const AppShell(),
          size: const Size(1000, 1000), seed: (l) => _seed(l, [_expense()]));
      Future<void> go(String label) async {
        await tester.tap(find.descendant(
            of: find.byType(NavigationRail), matching: find.text(label)));
        await _settle(tester);
      }

      await go('Transactions');
      await tester.tap(find.text('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Income'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await _settle(tester);
      expect(find.text('No transactions match the current filters.'),
          findsOneWidget);

      await go('Accounts');
      await go('Transactions');
      expect(find.text('No transactions match the current filters.'),
          findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await _settle(tester);
      expect(find.text('Lunch'), findsOneWidget);
    });
  });
}
