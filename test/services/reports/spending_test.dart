import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/query/ledger_filter.dart';
import 'package:expense_tracker/services/query/ledger_stats.dart';
import 'package:expense_tracker/services/reports/spending.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const usd = CurrencyCode('USD');
  const eur = CurrencyCode('EUR');

  var nextId = 0;
  Transaction tx(String? category, int amount,
      {CurrencyCode code = usd,
      TransactionType type = TransactionType.expense}) {
    Leg leg(AccountId account, int amount, [String? category]) => Leg(
          accountId: account,
          amount: Decimal.fromInt(amount),
          currencyCode: code,
          categoryPath: category == null ? null : CategoryPath(category),
        );
    return Transaction(
      id: TransactionId('${nextId++}'),
      date: DateTime(2026, 6),
      description: '',
      type: type,
      legs: [
        leg(const AccountId('a'), amount, category),
        leg(
            type == TransactionType.income
                ? Account.incomeId
                : Account.expenseId,
            -amount),
      ],
      createdAt: DateTime(2026, 6),
    );
  }

  Map<CurrencyCode, List<SpendingRow>> spending(List<Transaction> txs,
      {int depth = 1, LedgerFilter? filter}) {
    final query = spendingQuery(filter ?? spendingFilter, depth: depth);
    final template = Stats.defaults();
    final result = QueryResult.empty(query.groupBy, template);
    for (final t in txs) {
      result.add(t, query.filter, query.groupBy, template);
    }
    return spendingFrom(result);
  }

  SpendingRow row(String? category, int amount, {bool more = false}) =>
      SpendingRow(category == null ? null : CategoryPath(category),
          Decimal.fromInt(amount),
          hasBreakdown: more);

  test('ranks categories per currency, expenses only', () {
    expect(
      spending([
        tx('Food::Out', -10),
        tx('Food', -5),
        tx('Home', -80),
        tx(null, -1),
        tx('Trips', -9, code: eur),
        tx('Job', 500, type: TransactionType.income),
      ]),
      {
        usd: [row('Home', 80), row('Food', 15, more: true), row(null, 1)],
        eur: [row('Trips', 9)],
      },
    );
  });

  test('refunds reduce a category, even below zero', () {
    expect(spending([tx('Food', -10), tx('Food', 4), tx('Gear', 3)]), {
      usd: [row('Food', 6), row('Gear', -3)],
    });
  });

  test('breaks a category down, keeping what sits on it directly', () {
    expect(
      spending(
        [
          tx('Food', -5),
          tx('Food::Out', -10),
          tx('Food::Home::Veg', -2),
          tx('Foodie', -99),
        ],
        depth: 2,
        filter: narrowToCategory(spendingFilter, const CategoryPath('Food')),
      ),
      {
        usd: [
          row('Food::Out', 10),
          row('Food', 5),
          row('Food::Home', 2, more: true),
        ],
      },
    );
  });

  test('narrowing stays within the allowed categories', () {
    Set<CategoryPath>? narrow(Set<CategoryPath>? allowed, String to) =>
        narrowToCategory(
                LedgerFilter(categories: allowed), CategoryPath(to))
            .categories;
    const food = CategoryPath('Food');
    const out = CategoryPath('Food::Out');
    const home = CategoryPath('Home');
    expect(narrow(null, 'Food'), {food});
    expect(narrow({food, home}, 'Food'), {food});
    expect(narrow({food}, 'Food::Out'), {out});
    expect(narrow({out, home}, 'Food'), {out});
    expect(narrow({food, out}, 'Food'), {food});
  });
}
