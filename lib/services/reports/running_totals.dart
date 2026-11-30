import 'package:decimal/decimal.dart';

import '../../models/ids.dart';
import '../query/ledger_group.dart';
import '../query/ledger_stats.dart';

/// A total as of the end of the bucket starting at [date].
class SeriesPoint {
  final DateTime date;
  final Decimal value;

  const SeriesPoint(this.date, this.value);

  @override
  bool operator ==(Object other) =>
      other is SeriesPoint && other.date == date && other.value == value;

  @override
  int get hashCode => Object.hash(date, value);

  @override
  String toString() => 'SeriesPoint($date, $value)';
}

/// Turns the changes in [result], a query grouped by time, into a running total
/// per currency, oldest first. A currency's series starts with its first change
/// and has a point for each bucket in which it changed.
Map<CurrencyCode, List<SeriesPoint>> runningTotals(QueryResult result) {
  final buckets = [
    for (final child in result.children)
      (date: (child.key as TimeKey).bucketStart, sums: child.stats.sumByCurrency),
  ]..sort((a, b) => a.date.compareTo(b.date));

  final series = <CurrencyCode, List<SeriesPoint>>{};
  for (final bucket in buckets) {
    for (final MapEntry(key: code, value: delta) in bucket.sums.entries) {
      if (delta == Decimal.zero && series.containsKey(code)) continue;
      final points = series.putIfAbsent(code, () => []);
      final before = points.isEmpty ? Decimal.zero : points.last.value;
      points.add(SeriesPoint(bucket.date, before + delta));
    }
  }
  return series;
}

/// The part of [points] from [start]'s day on, opening with the total carried
/// into that day. All of them when [start] is null.
List<SeriesPoint> seriesFrom(List<SeriesPoint> points, DateTime? start) {
  if (start == null) return points;
  final day = DateTime.utc(start.year, start.month, start.day);
  final before = points.where((p) => p.date.isBefore(day)).lastOrNull;
  final after = points.where((p) => !p.date.isBefore(day));
  return [
    if (before != null && after.firstOrNull?.date != day)
      SeriesPoint(day, before.value),
    ...after,
  ];
}
