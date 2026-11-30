import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/ids.dart';
import '../services/app_settings.dart';
import '../services/query/time_bucket.dart';
import '../services/reports/flow.dart';
import '../services/standard_views.dart';
import 'ledger_provider.dart';
import 'settings_provider.dart';

part 'dashboard_provider.g.dart';

/// The current day, for anything that depends on the current period.
@riverpod
DateTime today(Ref ref) {
  final now = DateTime.now();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(midnight.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return DateTime(now.year, now.month, now.day);
}

/// The current dashboard period and the one before it.
typedef PeriodFlows = ({DashboardPeriod period, Flow current, Flow previous});

@riverpod
Stream<PeriodFlows> periodFlows(Ref ref) async* {
  final period =
      await ref.watch(settingsProvider.selectAsync((s) => s.dashboardPeriod));
  final bucket = switch (period) {
    DashboardPeriod.month => TimeBucket.month,
    DashboardPeriod.week => TimeBucket.week,
  };
  final start = bucket.startOf(ref.watch(todayProvider));
  yield* liveView(
    ref,
    switch (period) {
      DashboardPeriod.month => StandardView.monthlyFlow,
      DashboardPeriod.week => StandardView.weeklyFlow,
    },
    (result) {
      final flows = flowsFrom(result);
      return (
        period: period,
        current: flows[start] ?? const Flow(),
        previous: flows[bucket.shift(start, -1)] ?? const Flow(),
      );
    },
  );
}

/// The user's default currency, if set.
@riverpod
CurrencyCode? defaultCurrency(Ref ref) {
  final code = ref.watch(
      settingsProvider.select((s) => s.value?.defaultCurrencyCode));
  return code == null ? null : CurrencyCode(code);
}
