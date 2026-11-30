import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/providers/transactions_filter_provider.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/ui/screens/reports/net_worth_report_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test_harness.dart';
import 'report_fixture.dart';

void main() {
  Future<LedgerService> open(WidgetTester tester) async {
    final ledger = await pumpWithLedger(
      tester,
      const NetWorthReportScreen(),
      seed: (l) => seedReports(l, [
        entry('pay', 900, date: DateTime(2026, 4, 3)),
        transfer('save', 200, date: DateTime(2026, 4, 10)),
        entry('flight', -300, date: DateTime(2026, 5, 2), account: 'card'),
        entry('euros', 7, date: DateTime(2026, 5, 2), currency: 'EUR'),
      ]),
    );
    await drain(tester);
    return ledger;
  }

  List<double> values(WidgetTester tester, int chart) => [
        for (final spot in tester
            .widgetList<LineChart>(find.byType(LineChart))
            .elementAt(chart)
            .data
            .lineBarsData
            .single
            .spots)
          spot.y,
      ];

  Future<void> filterBy(WidgetTester tester, TransactionsFilter filter) async {
    ProviderScope.containerOf(
            tester.element(find.byType(NetWorthReportScreen)))
        .read(reportFilterStateProvider.notifier)
        .set(filter);
    await drain(tester);
    await drain(tester);
  }

  testWidgets('adds up assets and liabilities per currency', (tester) async {
    await open(tester);
    expect(find.text('€7.00'), findsOneWidget);
    expect(find.text(r'$600.00'), findsOneWidget);
    // The transfer between the user's own accounts changes nothing.
    expect(values(tester, 1), [900, 600, 600]);
    expect(find.text('Category'), findsNothing);
  });

  testWidgets('a date range keeps what was held before it', (tester) async {
    await open(tester);
    await filterBy(
        tester,
        TransactionsFilter(
            dateRange: DateTimeRange(
                start: DateTime(2026, 4, 20), end: DateTime(2026, 4, 30))));
    expect(values(tester, 0), [900, 900]);
    expect(find.text(r'$900.00'), findsOneWidget);
    expect(find.text('€7.00'), findsNothing); // only came later
  });

  testWidgets('accounts can be picked; a category filter is ignored',
      (tester) async {
    await open(tester);
    await filterBy(
        tester,
        const TransactionsFilter(
          accounts: {AccountId('card'), Account.expenseId},
          categories: {CategoryPath('Food')},
        ));
    expect(find.text(r'-$300.00'), findsOneWidget);
  });

  testWidgets('follows new transactions', (tester) async {
    final ledger = await open(tester);
    await tester.runAsync(
        () => ledger.save(entry('more', 50, date: DateTime(2026, 5, 9))));
    await drain(tester);
    await drain(tester);
    expect(find.text(r'$650.00'), findsOneWidget);
  });
}
