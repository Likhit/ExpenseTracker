import 'package:expense_tracker/services/query/time_bucket.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('startOf uses the calendar day, weeks from Monday', () {
    final sunday = DateTime(2026, 3, 1, 23, 59);
    expect(TimeBucket.day.startOf(sunday), DateTime.utc(2026, 3));
    expect(TimeBucket.week.startOf(sunday), DateTime.utc(2026, 2, 23));
    expect(TimeBucket.month.startOf(sunday), DateTime.utc(2026, 3));
    expect(TimeBucket.year.startOf(sunday), DateTime.utc(2026));
  });

  test('shift crosses years and months of different lengths', () {
    expect(TimeBucket.month.shift(DateTime.utc(2026), -1),
        DateTime.utc(2025, 12));
    expect(TimeBucket.month.shift(DateTime.utc(2026, 11), 3),
        DateTime.utc(2027, 2));
    expect(TimeBucket.week.shift(DateTime.utc(2026, 1, 5), -1),
        DateTime.utc(2025, 12, 29));
    expect(TimeBucket.day.shift(DateTime.utc(2026, 2, 28), 1),
        DateTime.utc(2026, 3));
    expect(TimeBucket.year.shift(DateTime.utc(2026), -1), DateTime.utc(2025));
  });
}
