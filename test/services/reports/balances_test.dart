import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/services/reports/balances.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const usd = CurrencyCode('USD');
  const eur = CurrencyCode('EUR');

  Account account(String id,
          {AccountType type = AccountType.asset, bool deleted = false}) =>
      Account(
          id: AccountId(id),
          path: id,
          type: type,
          deleted: deleted,
          createdAt: DateTime(2026));

  Balances balances(Map<String, Map<CurrencyCode, int>> values) => {
        for (final MapEntry(:key, :value) in values.entries)
          AccountId(key): {
            for (final e in value.entries) e.key: Decimal.fromInt(e.value),
          },
      };

  test('net worth is assets minus liabilities, per currency', () {
    expect(
      netWorth(
        balances({
          'cash': {usd: 100, eur: 5},
          'card': {usd: -30},
          'opening': {usd: -500},
          Account.expenseId.value: {usd: 40},
        }),
        [
          account('cash'),
          account('card', type: AccountType.liability),
          account('opening', type: AccountType.equity),
          account(Account.expenseId.value, type: AccountType.expense),
        ],
      ),
      {usd: Decimal.fromInt(70), eur: Decimal.fromInt(5)},
    );
  });

  test('deleted accounts still count', () {
    expect(
        netWorth(balances({'a': {usd: 3}}), [account('a', deleted: true)]),
        {usd: Decimal.fromInt(3)});
  });

  group('top accounts', () {
    List<String> top(Balances b, List<Account> accounts,
            {CurrencyCode? currency = usd, int count = 5}) =>
        [
          for (final a in topAccounts(b, accounts, currency, count: count))
            a.path,
        ];

    test('rank by the default currency, then the rest by name', () {
      final b = balances({
        'small': {usd: 1},
        'z': {eur: 900},
        'big': {usd: 50},
        'a': {eur: 2},
      });
      final accounts = [for (final id in b.keys) account(id.value)];
      expect(top(b, accounts), ['big', 'small', 'a', 'z']);
      expect(top(b, accounts, count: 1), ['big']);
      expect(top(b, accounts, currency: null), ['a', 'big', 'small', 'z']);
    });

    test('only active assets that were used', () {
      final b = balances({
        'gone': {usd: 9},
        'card': {usd: 9},
        'cash': {usd: 1},
      });
      expect(
        top(b, [
          account('gone', deleted: true),
          account('card', type: AccountType.liability),
          account('cash'),
          account('unused'),
        ]),
        ['cash'],
      );
    });
  });
}
