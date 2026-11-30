import 'package:expense_tracker/ui/screens/reports/income_expense_report_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test_harness.dart';
import 'report_fixture.dart';

void main() {
  Future<void> open(WidgetTester tester,
      {Size size = const Size(800, 1600)}) async {
    await pumpWithLedger(
      tester,
      const IncomeExpenseReportScreen(),
      size: size,
      seed: (l) => seedReports(l, [
        entry('pay', 900, date: DateTime(2026, 4, 3), category: 'Job'),
        entry('rent', -55, date: DateTime(2026, 4, 20), category: 'Home'),
        entry('food', -20, date: DateTime(2026, 6, 1), category: 'Food'),
        entry('trip', -9, date: DateTime(2026, 6, 2), currency: 'EUR'),
        transfer('move', 70),
      ]),
    );
    await drain(tester);
  }

  List<List<double>> bars(WidgetTester tester, int chart) => [
        for (final group in tester
            .widgetList<BarChart>(find.byType(BarChart))
            .elementAt(chart)
            .data
            .barGroups)
          [for (final rod in group.barRods) rod.toY],
      ];

  testWidgets('charts each currency by month, gaps included', (tester) async {
    await open(tester);
    // EUR first (by code, no default set), and both over the same months.
    expect(bars(tester, 0), [
      [0, 0],
      [0, 0],
      [0, 9]
    ]);
    expect(bars(tester, 1), [
      [900, 55],
      [0, 0],
      [0, 20]
    ]);
  });

  testWidgets('lists the exact figures, newest first', (tester) async {
    await open(tester);
    expect(find.text(r'Income $900.00 · Expenses -$55.00'), findsOneWidget);
    expect(find.text(r'$845.00'), findsOneWidget);
    expect(find.text('May 2026'), findsNWidgets(2)); // chart labels only
    final june = tester.getTopLeft(find.text('June 2026').last).dy;
    expect(june, lessThan(tester.getTopLeft(find.text('April 2026')).dy));
  });

  testWidgets('switches to weeks', (tester) async {
    await open(tester);
    await tester.tap(find.text('Week'));
    await drain(tester);
    expect(find.text('Week of Mar 30, 2026'), findsOneWidget);
    expect(find.text('Week of Jun 1, 2026'), findsNWidgets(2));
    expect(bars(tester, 1), hasLength(10));
  });

  testWidgets('the category filter applies', (tester) async {
    await open(tester);
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await drain(tester);
    await drain(tester);
    expect(bars(tester, 0), [
      [0, 20]
    ]);
  });

  testWidgets('fits a small phone', (tester) async {
    await open(tester, size: const Size(320, 640));
    expect(find.byType(BarChart), findsAtLeastNWidgets(1));
  });
}
