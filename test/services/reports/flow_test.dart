import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/services/query/time_bucket.dart';
import 'package:expense_tracker/services/reports/flow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const usd = CurrencyCode('USD');
  Flow income(int amount) => Flow(income: {usd: Decimal.fromInt(amount)});
  List<String> months(Map<DateTime, Flow> flows, {int count = 12}) => [
        for (final (start, flow)
            in recentFlows(flows, TimeBucket.month, count: count))
          '${start.year}-${start.month}: ${flow.income[usd] ?? '-'}',
      ];

  test('recent flows fill gaps and stop at the first period', () {
    expect(
      months({
        DateTime.utc(2026, 2): income(3),
        DateTime.utc(2025, 11): income(1),
      }),
      ['2025-11: 1', '2025-12: -', '2026-1: -', '2026-2: 3'],
    );
  });

  test('recent flows keep only the latest', () {
    expect(
      months({
        DateTime.utc(2026, 2): income(3),
        DateTime.utc(2020): income(1),
      }, count: 2),
      ['2026-1: -', '2026-2: 3'],
    );
    expect(months({}), isEmpty);
  });

  test('net adds up per currency', () {
    const eur = CurrencyCode('EUR');
    expect(
      Flow(
        income: {usd: Decimal.fromInt(5)},
        expenses: {usd: Decimal.fromInt(-7), eur: Decimal.fromInt(-1)},
      ).net,
      {usd: Decimal.fromInt(-2), eur: Decimal.fromInt(-1)},
    );
  });
}
