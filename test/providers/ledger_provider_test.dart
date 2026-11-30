import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:expense_tracker/app_info.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/providers/balances_provider.dart';
import 'package:expense_tracker/providers/ledger_provider.dart';
import 'package:expense_tracker/services/query/ledger_stats.dart';
import 'package:expense_tracker/services/standard_views.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs the real providers over a temporary home directory.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const usd = CurrencyCode('USD');
  const cash = AccountId('cash');
  late Directory home;

  setUp(() async {
    home = await Directory.systemTemp.createTemp('ledger_provider_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        final dir = Directory('${home.path}/${call.method}');
        await dir.create(recursive: true);
        return dir.path;
      },
    );
  });

  tearDown(() => home.delete(recursive: true));

  Transaction expense(String id, String amount) => Transaction(
        id: TransactionId(id),
        date: DateTime(2026, 6, 3),
        description: id,
        type: TransactionType.expense,
        legs: [
          Leg(
              accountId: cash,
              amount: -Decimal.parse(amount),
              currencyCode: usd),
          Leg(
              accountId: Account.expenseId,
              amount: Decimal.parse(amount),
              currencyCode: usd),
        ],
        createdAt: DateTime(2026, 6, 3),
      );

  Future<T> inApp<T>(Future<T> Function(ProviderContainer) body) async {
    final container = ProviderContainer();
    try {
      return await body(container);
    } finally {
      container.dispose();
    }
  }

  Future<Object?> cashBalance(ProviderContainer c) async {
    final sub = c.listen(balancesProvider, (_, _) {});
    final balances = await c.read(balancesProvider.future);
    sub.close();
    return balances[cash]?[usd]?.toString();
  }

  test('views are saved and restored on the next start', () async {
    await inApp((c) async {
      final ledger = await c.read(ledgerProvider.future);
      await ledger.save(expense('a', '20'));
      await ledger.save(expense('b', '5'));
      expect(await cashBalance(c), '-25');
    });
    expect(
        File('${home.path}/getApplicationSupportDirectory/$appName/views.db')
            .existsSync(),
        isTrue);
    await inApp((c) async {
      final ledger = await c.read(ledgerProvider.future);
      final result = ledger.viewResult(StandardView.balances.name).result;
      // Restored rather than replayed: totals without the rows.
      expect(result.transactions, isEmpty);
      expect(await cashBalance(c), '-25');
    });
  });

  test('deleting the last transaction clears a restored balance', () async {
    await inApp((c) async =>
        (await c.read(ledgerProvider.future)).save(expense('a', '20')));
    await inApp((c) async {
      final ledger = await c.read(ledgerProvider.future);
      await ledger.delete(expense('a', '20'));
      expect(await cashBalance(c), isNull);
      expect(await ledger.computeBalances(), isEmpty);
    });
  });

  test('a broken view cache does not stop the app', () async {
    // A directory where the database file should be.
    await Directory(
            '${home.path}/getApplicationSupportDirectory/$appName/views.db')
        .create(recursive: true);
    await inApp((c) async {
      final ledger = await c.read(ledgerProvider.future);
      await ledger.save(expense('a', '20'));
      expect(await cashBalance(c), '-20');
    });
  });
}
