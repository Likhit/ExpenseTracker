import 'package:decimal/decimal.dart';

import '../../models/ids.dart';
import '../query/ledger_group.dart';
import '../query/ledger_stats.dart';

typedef Balances = Map<AccountId, Map<CurrencyCode, Decimal>>;

/// Reads [result], a query grouped by account and then currency. Accounts and
/// currencies without transactions are left out.
Balances balancesFrom(QueryResult result) {
  final balances = <AccountId, Map<CurrencyCode, Decimal>>{};
  for (final account in result.children) {
    final perCurrency = <CurrencyCode, Decimal>{};
    for (final currency in account.children) {
      // A restored view keeps buckets whose transactions are all gone.
      if (currency.stats.count == 0) continue;
      final code = (currency.key as CurrencyKey).code;
      perCurrency[code] = currency.stats.sumByCurrency[code] ?? Decimal.zero;
    }
    if (perCurrency.isNotEmpty) {
      balances[(account.key as AccountKey).id] = perCurrency;
    }
  }
  return balances;
}
