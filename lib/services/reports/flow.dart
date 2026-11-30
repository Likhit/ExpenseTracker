import 'package:decimal/decimal.dart';

import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../query/ledger_group.dart';
import '../query/ledger_stats.dart';

/// Income and expenses of one period, per currency. Income is positive and
/// expenses negative, so a refund shows up as a smaller expense.
class Flow {
  final Map<CurrencyCode, Decimal> income;
  final Map<CurrencyCode, Decimal> expenses;

  const Flow({this.income = const {}, this.expenses = const {}});

  /// Income plus expenses.
  Map<CurrencyCode, Decimal> get net => addAmounts(income, expenses);
}

/// Reads [result], a query over `StandardView.flowFilter` (or narrower) grouped
/// by time and then transaction type, into a [Flow] per bucket start.
Map<DateTime, Flow> flowsFrom(QueryResult result) => {
      for (final bucket in result.children)
        (bucket.key as TimeKey).bucketStart: Flow(
          income: _sums(bucket, TransactionType.income),
          expenses: _sums(bucket, TransactionType.expense),
        ),
    };

Map<CurrencyCode, Decimal> _sums(QueryResult bucket, TransactionType type) {
  for (final child in bucket.children) {
    if (child.key == GroupKey.transactionType(type)) {
      // Zero sums are either leftovers in a restored view or not worth showing.
      return {
        for (final MapEntry(:key, :value) in child.stats.sumByCurrency.entries)
          if (value != Decimal.zero) key: value,
      };
    }
  }
  return const {};
}

/// Currency-wise sum.
Map<CurrencyCode, Decimal> addAmounts(
    Map<CurrencyCode, Decimal> a, Map<CurrencyCode, Decimal> b) {
  final sum = {...a};
  b.forEach((code, amount) =>
      sum.update(code, (v) => v + amount, ifAbsent: () => amount));
  return sum;
}

/// The last [count] periods up to the latest in [flows], oldest first, with
/// empty ones filled in. Starts no earlier than the first period in [flows].
List<(DateTime, Flow)> recentFlows(
    Map<DateTime, Flow> flows, TimeBucket bucket,
    {int count = 12}) {
  if (flows.isEmpty) return const [];
  final starts = flows.keys.toList()..sort();
  return [
    for (var back = count - 1; back >= 0; back--)
      if (bucket.shift(starts.last, -back) case final start
          when !start.isBefore(starts.first))
        (start, flows[start] ?? const Flow()),
  ];
}
