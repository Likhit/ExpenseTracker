import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/providers/transactions_filter_provider.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/ui/screens/account_details_screen.dart';
import 'package:expense_tracker/ui/screens/reports/balances_report_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test_harness.dart';
import 'report_fixture.dart';

void main() {
  Future<LedgerService> open(WidgetTester tester,
      {Size size = const Size(800, 1200)}) async {
    final ledger = await pumpWithLedger(
      tester,
      const BalancesReportScreen(),
      size: size,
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

  Finder row(String label, String amounts) => find.ancestor(
      of: find.text(label), matching: find.widgetWithText(ListTile, amounts));

  testWidgets('lists every account with totals', (tester) async {
    await open(tester);
    expect(row('cash', '€7.00\n\$700.00'), findsOneWidget);
    expect(row('bank', r'$200.00'), findsOneWidget);
    expect(row('card', r'-$300.00'), findsOneWidget);
    expect(row('Total assets', '€7.00\n\$900.00'), findsOneWidget);
    expect(row('Total liabilities', r'-$300.00'), findsOneWidget);
    expect(row('Net worth', '€7.00\n\$600.00'), findsOneWidget);
    expect(find.text('Expense'), findsNothing);
  });

  testWidgets('a date range shows the balances at its end', (tester) async {
    await open(tester);
    ProviderScope.containerOf(
            tester.element(find.byType(BalancesReportScreen)))
        .read(reportFilterStateProvider.notifier)
        .set(TransactionsFilter(
            dateRange: DateTimeRange(
                start: DateTime(2026, 4, 9), end: DateTime(2026, 4, 9))));
    await drain(tester);
    await drain(tester);
    expect(row('cash', r'$900.00'), findsOneWidget);
    expect(row('bank', '—'), findsOneWidget);
    expect(row('Net worth', r'$900.00'), findsOneWidget);
  });

  testWidgets('a deleted account shows while it holds something',
      (tester) async {
    final ledger = await open(tester);
    await tester.runAsync(() async {
      for (final id in ['bank', 'card']) {
        await ledger.delete((await ledger.accounts.get(AccountId(id)))!);
      }
      await ledger.save(entry('payoff', 300, account: 'card'));
    });
    await drain(tester);
    await drain(tester);
    expect(row('bank', 'Deleted'), findsOneWidget);
    expect(find.text('card'), findsNothing);
    expect(row('Net worth', '€7.00\n\$900.00'), findsOneWidget);
  });

  testWidgets('an account opens its details', (tester) async {
    await open(tester, size: const Size(360, 900));
    await tester.tap(find.text('bank'));
    await drain(tester);
    expect(find.byType(AccountDetailsScreen), findsOneWidget);
  });

  testWidgets('says when there are no accounts', (tester) async {
    await pumpWithLedger(tester, const BalancesReportScreen(),
        seed: (l) => l.save(entry('x', 1, account: 'gone')));
    await drain(tester);
    expect(find.text('Nothing to show.'), findsOneWidget);
  });
}
