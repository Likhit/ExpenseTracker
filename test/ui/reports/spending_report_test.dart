import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/ui/screens/reports/reports_screen.dart';
import 'package:expense_tracker/ui/screens/reports/spending_report_screen.dart';
import 'package:expense_tracker/ui/widgets/transaction_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test_harness.dart';
import 'report_fixture.dart';

Future<void> _settle(WidgetTester tester) async {
  await drain(tester);
  await drain(tester);
}

void main() {
  Future<LedgerService> open(WidgetTester tester,
      {Size size = const Size(800, 1200)}) async {
    final ledger = await pumpWithLedger(
      tester,
      const ReportsScreen(),
      size: size,
      seed: (l) => seedReports(l, [
        entry('pizza', -30, category: 'Food::Out'),
        entry('veg', -10, category: 'Food::Home', account: 'bank'),
        entry('snack', -5, category: 'Food'),
        entry('rent', -55, category: 'Home'),
        entry('mystery', -1),
        entry('train', -9, category: 'Trips', currency: 'EUR'),
        entry('pay', 900, category: 'Job'),
        transfer('move', 70),
      ]),
    );
    await tester.tap(find.text('Spending by category'));
    await _settle(tester);
    return ledger;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await _settle(tester);
  }

  testWidgets('ranks categories per currency', (tester) async {
    await open(tester);
    expect(find.text(r'$101.00 spent'), findsOneWidget);
    expect(find.text('€9.00 spent'), findsOneWidget);
    expect(find.text(r'$55.00'), findsOneWidget);
    expect(find.text('54%'), findsOneWidget);
    expect(find.text(r'$45.00'), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(find.text('Job'), findsNothing);
    expect(tester.getTopLeft(find.text('Home')).dy,
        lessThan(tester.getTopLeft(find.text('Food')).dy));
  });

  testWidgets('breaks down to the transactions', (tester) async {
    await open(tester);
    await tap(tester, find.text('Food'));
    expect(find.text(r'$45.00 spent'), findsOneWidget);
    expect(find.text('Out'), findsOneWidget);
    expect(find.text('Food (directly)'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget); // Food::Home

    await tap(tester, find.text('Food (directly)'));
    expect(find.byType(SpendingTransactionsScreen), findsOneWidget);
    expect(find.byType(TransactionRow), findsOneWidget);
    expect(find.text('snack'), findsOneWidget);
  });

  testWidgets('a category without subcategories lists its transactions',
      (tester) async {
    await open(tester);
    await tap(tester, find.text('Uncategorized'));
    expect(find.byType(TransactionRow), findsOneWidget);
    expect(find.text('mystery'), findsOneWidget);
  });

  testWidgets('the filter narrows the report and what it drills into',
      (tester) async {
    await open(tester);
    await tap(tester, find.text('Account'));
    expect(find.text('Income'), findsNothing); // built-ins make no sense here
    await tap(tester, find.text('bank'));
    await tap(tester, find.text('Apply'));
    expect(find.text(r'$10.00 spent'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    await tap(tester, find.text('Food'));
    expect(find.text('Out'), findsNothing);
    await tap(tester, find.text('Home'));
    expect(find.text('veg'), findsOneWidget);
    expect(find.byType(TransactionRow), findsOneWidget);
  });

  testWidgets('the filter is still set when the report is reopened',
      (tester) async {
    await open(tester);
    await tap(tester, find.text('Account'));
    await tap(tester, find.text('bank'));
    await tap(tester, find.text('Apply'));
    await tap(tester, find.byType(BackButton));
    await tap(tester, find.text('Spending by category'));
    expect(find.text(r'$10.00 spent'), findsOneWidget);
  });

  testWidgets('follows new transactions', (tester) async {
    final ledger = await open(tester);
    await tester.runAsync(
        () => ledger.save(entry('gas', -100, category: 'Car')));
    await _settle(tester);
    expect(find.text(r'$201.00 spent'), findsOneWidget);
    expect(find.text('Car'), findsOneWidget);
  });

  testWidgets('fits a small phone', (tester) async {
    await open(tester, size: const Size(320, 640));
    expect(find.text(r'$101.00 spent'), findsOneWidget);
  });

  testWidgets('says when there is nothing', (tester) async {
    await pumpWithLedger(tester, const SpendingReportScreen());
    await _settle(tester);
    expect(find.text('Nothing to show.'), findsOneWidget);
  });
}
