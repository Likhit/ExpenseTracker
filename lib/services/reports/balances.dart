import 'package:decimal/decimal.dart';

import '../../models/account.dart';
import '../../models/ids.dart';
import '../query/ledger_group.dart';
import '../query/ledger_stats.dart';
import 'flow.dart';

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

/// What the user owns minus what they owe, per currency. Deleted accounts still
/// count: deleting one hides it, but doesn't undo its transactions.
Map<CurrencyCode, Decimal> netWorth(
    Balances balances, Iterable<Account> accounts) {
  var total = <CurrencyCode, Decimal>{};
  for (final account in accounts) {
    if (!account.countsToNetWorth) continue;
    total = addAmounts(total, balances[account.id] ?? const {});
  }
  return total;
}

extension NetWorthAccount on Account {
  bool get countsToNetWorth =>
      type == AccountType.asset || type == AccountType.liability;
}

/// The [count] active asset accounts holding the most. Amounts in different
/// currencies can't be compared, so accounts holding [currency] come first,
/// ordered by how much of it, and then the rest by name.
List<Account> topAccounts(
    Balances balances, Iterable<Account> accounts, CurrencyCode? currency,
    {int count = 5}) {
  Decimal? held(Account a) => balances[a.id]?[currency];
  final candidates = [
    for (final a in accounts)
      if (!a.deleted && a.type == AccountType.asset && balances[a.id] != null) a,
  ]..sort((a, b) {
      final inA = held(a);
      final inB = held(b);
      if (inA != null && inB != null && inA != inB) return inB.compareTo(inA);
      if ((inA == null) != (inB == null)) return inA == null ? 1 : -1;
      return a.path.compareTo(b.path);
    });
  return candidates.take(count).toList();
}
