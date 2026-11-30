import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/query/ledger_group.dart';
import 'package:expense_tracker/services/query/ledger_stats.dart';
import 'package:expense_tracker/services/query/view_store.dart';
import 'package:expense_tracker/services/reports/balances.dart';
import 'package:expense_tracker/services/standard_views.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('std_views_'));
  tearDown(() => dir.delete(recursive: true));

  Future<LedgerService> open([ViewStore? store]) async {
    final ledger = await LedgerService.create(
      accountsPath: '${dir.path}/accounts.jsonl',
      categoriesPath: '${dir.path}/categories.jsonl',
      currenciesPath: '${dir.path}/currencies.jsonl',
      transactionsPath: '${dir.path}/transactions.jsonl',
      viewStore: store,
    );
    await registerStandardViews(ledger);
    return ledger;
  }

  Leg leg(String account, int amount) => Leg(
      accountId: AccountId(account),
      amount: Decimal.fromInt(amount),
      currencyCode: const CurrencyCode('USD'));

  Transaction tx(String id, DateTime date, TransactionType type, int amount) =>
      Transaction(
        id: TransactionId(id),
        date: date,
        description: id,
        type: type,
        legs: switch (type) {
          TransactionType.expense => [
              leg('cash', -amount),
              leg(Account.expenseId.value, amount)
            ],
          TransactionType.income => [
              leg(Account.incomeId.value, -amount),
              leg('cash', amount)
            ],
          TransactionType.transfer => [leg('cash', -amount), leg('bank', amount)],
        },
        createdAt: date,
      );

  Map<String, String> flow(LedgerService ledger, StandardView view) => {
        for (final time in ledger.viewResult(view.name).result.children)
          for (final type in time.children)
            '${(time.key as TimeKey).bucketStart.toIso8601String().substring(0, 10)} '
                    '${(type.key as TransactionTypeKey).type.name}':
                type.stats.sumByCurrency.values.single.toString(),
      };

  test('flows split income and expenses by period and ignore transfers',
      () async {
    final ledger = await open();
    await ledger.save(tx('a', DateTime(2026, 6, 1), TransactionType.income, 900));
    await ledger.save(tx('b', DateTime(2026, 6, 7), TransactionType.expense, 20));
    await ledger.save(tx('c', DateTime(2026, 6, 8), TransactionType.expense, 5));
    await ledger.save(tx('d', DateTime(2026, 7, 1), TransactionType.expense, 7));
    await ledger.save(tx('e', DateTime(2026, 7, 1), TransactionType.transfer, 50));
    expect(flow(ledger, StandardView.monthlyFlow), {
      '2026-06-01 income': '900',
      '2026-06-01 expense': '-25',
      '2026-07-01 expense': '-7',
    });
    // Weeks start on Monday; 1 June 2026 is one.
    expect(flow(ledger, StandardView.weeklyFlow), {
      '2026-06-01 income': '900',
      '2026-06-01 expense': '-20',
      '2026-06-08 expense': '-5',
      '2026-06-29 expense': '-7',
    });
  });

  test('balances agree with a fresh query through edits and a restart',
      () async {
    final db = await newDatabaseFactoryMemory().openDatabase('v.db');
    final day = DateTime(2026, 6, 1);
    final a = await open(ViewStore(db));
    await a.save(tx('a', day, TransactionType.income, 900));
    await a.save(tx('b', day, TransactionType.transfer, 50));

    final b = await open(ViewStore(db));
    await b.save(tx('a', day, TransactionType.income, 800));
    await b.delete(tx('b', day, TransactionType.transfer, 50));
    final viewed = balancesFrom(b.viewResult(StandardView.balances.name).result);
    expect(viewed, await b.computeBalances());
    expect(viewed.keys, {Account.incomeId, const AccountId('cash')});
  });

  test('ledgers sharing a database keep their views apart', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('v.db');
    final a = await open(ViewStore(db, ledger: '/a'));
    await a.save(tx('a', DateTime(2026), TransactionType.income, 900));
    expect(await ViewStore(db, ledger: '/b').load('balances'), isNull);
    expect(await ViewStore(db, ledger: '/a').load('balances'), isNotNull);
  });
}
