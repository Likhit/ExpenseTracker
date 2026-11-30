import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/currency.dart';
import '../models/ids.dart';
import '../services/reports/balances.dart';
import '../services/standard_views.dart';
import 'ledger_provider.dart';

part 'balances_provider.g.dart';

/// Per-account, per-currency balances, read from a maintained view.
@riverpod
Stream<Balances> balances(Ref ref) =>
    liveView(ref, StandardView.balances, balancesFrom);

/// Currencies indexed by code, for fast leg → currency lookups in money
/// formatting. Includes soft-deleted entries so an old leg whose currency was
/// later removed still renders with the right `decimalPlaces`.
@riverpod
Map<CurrencyCode, Currency> currenciesByCode(Ref ref) {
  final list = ref.watch(currenciesProvider).value ?? const [];
  return {for (final c in list) c.code: c};
}
