import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/query/ledger_filter.dart';
import 'package:expense_tracker/services/query/ledger_group.dart';
import 'package:expense_tracker/services/query/ledger_stats.dart';
import 'package:expense_tracker/services/reports/running_totals.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const usd = CurrencyCode('USD');
  const eur = CurrencyCode('EUR');
  const groupBy = [GroupDimension.byTime(TimeBucket.day)];

  var nextId = 0;
  Transaction tx(int day, String amount, [CurrencyCode code = usd]) =>
      Transaction(
        id: TransactionId('${nextId++}'),
        date: DateTime(2026, 6, day, 15),
        description: '',
        type: TransactionType.expense,
        legs: [
          Leg(
              accountId: const AccountId('a'),
              amount: Decimal.parse(amount),
              currencyCode: code),
        ],
        createdAt: DateTime(2026),
      );

  Map<CurrencyCode, List<SeriesPoint>> totals(List<Transaction> txs) {
    final template = Stats.defaults();
    final result = QueryResult.empty(groupBy, template);
    for (final t in txs) {
      result.add(t, const LedgerFilter(), groupBy, template);
    }
    return runningTotals(result);
  }

  SeriesPoint point(int day, String value) =>
      SeriesPoint(DateTime.utc(2026, 6, day), Decimal.parse(value));

  test('nothing in, nothing out', () => expect(totals([]), isEmpty));

  test('accumulates in date order whatever the input order', () {
    expect(totals([tx(5, '-30'), tx(1, '100'), tx(5, '1')]), {
      usd: [point(1, '100'), point(5, '71')],
    });
  });

  test('currencies accumulate independently', () {
    expect(totals([tx(1, '100'), tx(2, '10', eur), tx(3, '5')]), {
      usd: [point(1, '100'), point(3, '105')],
      eur: [point(2, '10')],
    });
  });

  test('days that cancel out add no point', () {
    expect(totals([tx(1, '100'), tx(2, '10'), tx(2, '-10')]), {
      usd: [point(1, '100')],
    });
  });

  group('seriesFrom', () {
    final points = [point(1, '100'), point(5, '70'), point(9, '80')];

    test('opens with the total carried in', () {
      expect(seriesFrom(points, DateTime(2026, 6, 6, 9)),
          [point(6, '70'), point(9, '80')]);
      expect(seriesFrom(points, DateTime(2026, 6, 20)), [point(20, '80')]);
    });

    test('carries nothing in on a day that has its own total', () {
      expect(seriesFrom(points, DateTime(2026, 6, 5)),
          [point(5, '70'), point(9, '80')]);
    });

    test('starts with the series when that is later', () {
      expect(seriesFrom(points, DateTime(2026)), points);
      expect(seriesFrom(points, null), points);
    });
  });
}
