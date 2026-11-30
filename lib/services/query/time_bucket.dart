/// Time-bucket granularity for grouping by time.
enum TimeBucket {
  day,
  week,
  month,
  year;

  /// Start of the bucket [date]'s calendar day falls in, as midnight UTC.
  /// Weeks start on Monday.
  DateTime startOf(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    return switch (this) {
      TimeBucket.day => day,
      TimeBucket.week => day.subtract(Duration(days: day.weekday - 1)),
      TimeBucket.month => DateTime.utc(date.year, date.month),
      TimeBucket.year => DateTime.utc(date.year),
    };
  }

  /// The start of the bucket [count] after the one starting at [start].
  DateTime shift(DateTime start, int count) => switch (this) {
        TimeBucket.day => start.add(Duration(days: count)),
        TimeBucket.week => start.add(Duration(days: 7 * count)),
        TimeBucket.month => DateTime.utc(start.year, start.month + count),
        TimeBucket.year => DateTime.utc(start.year + count),
      };
}
