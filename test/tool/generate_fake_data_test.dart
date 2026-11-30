import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/ledger_state.dart';
import 'package:expense_tracker/services/reports/balances.dart';
import 'package:expense_tracker/services/standard_views.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/generate_fake_data.dart';

void main() {
  late Directory dir;
  final today = DateTime(2026, 11, 30);

  setUp(() async => dir = await Directory.systemTemp.createTemp('fake_data_'));
  tearDown(() => dir.delete(recursive: true));

  Future<LedgerService> open() async {
    final ledger = await LedgerService.create(
      accountsPath: '${dir.path}/accounts.jsonl',
      categoriesPath: '${dir.path}/categories.jsonl',
      currenciesPath: '${dir.path}/currencies.jsonl',
      transactionsPath: '${dir.path}/transactions.jsonl',
    );
    await registerStandardViews(ledger);
    return ledger;
  }

  test('writes a valid ledger covering what the app can show', () async {
    final count = await generateFakeData(dir, today: today);
    final ledger = await open();
    expect(ledger.state, isA<LedgerReady>());

    final txs = await ledger.transactions.getAll();
    expect(txs, hasLength(count));
    final accounts = {for (final a in await ledger.accounts.getAll()) a.id};
    final currencies = {
      for (final c in await ledger.currencies.getAll()) c.code,
    };
    final categories = {
      for (final c in await ledger.categories.getAll()) c.path,
    };
    for (final tx in txs) {
      expect(tx.validate().isValid, isTrue, reason: tx.description);
      expect(tx.date.isAfter(today), isFalse);
      for (final leg in tx.legs) {
        expect(accounts, contains(leg.accountId));
        expect(currencies, contains(leg.currencyCode));
        if (leg.categoryPath case final path?) {
          expect(categories, contains(path));
        }
      }
    }
    expect({for (final t in txs) t.type}, TransactionType.values.toSet());
    expect(txs.where((t) => t.deleted), isNotEmpty);
    expect(txs.where((t) => t.updatedAt != null && !t.deleted), isNotEmpty);
    expect(txs.where((t) => t.metadata != null), isNotEmpty);
  });

  test('balances look like someone\'s', () async {
    await generateFakeData(dir, today: today);
    final ledger = await open();
    final balances =
        balancesFrom(ledger.viewResult(StandardView.balances.name).result);
    const usd = CurrencyCode('USD');
    Decimal held(String account) => balances[AccountId(account)]![usd]!;
    expect(held('fake-checking'), greaterThan(Decimal.zero));
    expect(held('fake-savings'), greaterThan(Decimal.fromInt(8000)));
    expect(held('fake-cash'), greaterThan(Decimal.zero));
    // Paid off monthly, so never more than about a month's worth.
    expect(held('fake-card'), lessThanOrEqualTo(Decimal.zero));
    expect(held('fake-card'), greaterThan(Decimal.fromInt(-2500)));
    expect(balances[Account.expenseId]![usd]!, greaterThan(Decimal.zero));
  });

  test('the same seed gives the same transactions', () async {
    Future<List<String>> generate(int seed) async {
      await generateFakeData(dir, months: 3, seed: seed, today: today);
      return [
        for (final t in await (await open()).transactions.getAll())
          '${t.id.value} ${t.date} ${t.description} ${t.legs}',
      ];
    }

    final first = await generate(1);
    expect(await generate(1), first);
    expect(await generate(2), isNot(first));
  });

  test('replaces ledger files and conflict copies, nothing else', () async {
    File file(String name) => File('${dir.path}/$name');
    await file('transactions (1).jsonl').writeAsString('stale');
    await file('accounts.jsonl').writeAsString('stale');
    await file('notes.txt').writeAsString('mine');
    await generateFakeData(dir, months: 1, today: today);
    expect(file('transactions (1).jsonl').existsSync(), isFalse);
    expect(file('notes.txt').readAsStringSync(), 'mine');
    expect((await open()).state, isA<LedgerReady>());
  });

  test('works on any day, for any length', () async {
    for (final day in [DateTime(2026, 1, 1), DateTime(2028, 2, 29)]) {
      expect(await generateFakeData(dir, months: 1, today: day), isPositive);
    }
  });
}
