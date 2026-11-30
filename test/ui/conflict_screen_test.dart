import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:expense_tracker/app.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/providers/ledger_provider.dart';
import 'package:expense_tracker/providers/settings_provider.dart';
import 'package:expense_tracker/services/app_settings.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/ledger_state.dart';
import 'package:expense_tracker/services/settings_store.dart';
import 'package:expense_tracker/services/standard_views.dart';
import 'package:expense_tracker/ui/format/conflict_fields.dart';
import 'package:expense_tracker/ui/screens/conflict_screen.dart';
import 'package:expense_tracker/ui/widgets/app_shell.dart';

import 'test_harness.dart';

Transaction _tx(String id, String description, {String amount = '10'}) =>
    Transaction(
      id: TransactionId(id),
      date: DateTime(2026, 6, 1),
      description: description,
      type: TransactionType.expense,
      legs: [
        Leg(
          accountId: const AccountId('chase'),
          amount: Decimal.parse('-$amount'),
          currencyCode: const CurrencyCode('USD'),
        ),
        Leg(
          accountId: Account.expenseId,
          amount: Decimal.parse(amount),
          currencyCode: const CurrencyCode('USD'),
        ),
      ],
      createdAt: DateTime(2026, 6, 1),
    );

Future<LedgerService> _open(String path) async {
  final ledger = await LedgerService.create(
      accountsPath: '$path/accounts.jsonl',
      categoriesPath: '$path/categories.jsonl',
      currenciesPath: '$path/currencies.jsonl',
      transactionsPath: '$path/transactions.jsonl',
  );
  await registerStandardViews(ledger);
  return ledger;
}

/// Runs the whole app over a ledger where `t1` and `t2` were edited on two
/// devices. The conflict copy is only put in place by [dropCopy].
class _Fixture {
  late final Directory root;
  late LedgerService ledger;
  late final SettingsStore settings;

  Future<void> dropCopy() => File('${root.path}/b/transactions.jsonl')
      .copy('${root.path}/a/transactions (1).jsonl');

  static Future<_Fixture> create(WidgetTester tester,
      {required bool conflictedAtStart, Size size = const Size(800, 1400)}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = _Fixture();
    await tester.runAsync(() async {
      f.root = await Directory.systemTemp.createTemp('conflict_ui_');
      for (final d in ['a', 'b']) {
        await Directory('${f.root.path}/$d').create();
      }
      f.ledger = await _open('${f.root.path}/a');
      await f.ledger.save(Account(
        id: const AccountId('chase'),
        path: 'Chase::Checking',
        type: AccountType.asset,
        createdAt: DateTime(2026),
      ));
      await f.ledger.save(_tx('t1', 'base'));
      await f.ledger.save(_tx('t2', 'base'));
      await File('${f.root.path}/a/transactions.jsonl')
          .copy('${f.root.path}/b/transactions.jsonl');
      await f.ledger.save(_tx('t1', 'Our lunch', amount: '15'));
      await f.ledger.save(_tx('t2', 'Our bus'));
      final b = await _open('${f.root.path}/b');
      await b.save(_tx('t1', 'Their lunch', amount: '99'));
      await b.save(_tx('t2', 'Their bus'));
      await b.dispose();
      if (conflictedAtStart) {
        await f.dropCopy();
        await f.ledger.dispose();
        f.ledger = await _open('${f.root.path}/a');
      }
      f.settings =
          await memorySettingsStore(const AppSettings(onboardingComplete: true));
    });
    addTearDown(() async {
      await f.ledger.dispose();
      await f.root.delete(recursive: true);
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ledgerProvider.overrideWith((ref) async => f.ledger),
        settingsStoreProvider.overrideWith((ref) async => f.settings),
      ],
      child: const ExpenseTrackerApp(),
    ));
    await drain(tester);
    return f;
  }

  Future<String> description(WidgetTester tester, String id) async =>
      (await tester.runAsync(() => ledger.transactions.get(TransactionId(id))))!
          .description;
}

FilledButton _apply(WidgetTester tester) =>
    tester.widget(find.widgetWithText(FilledButton, 'Apply'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

/// Taps Apply and waits for it to finish. Applying is a long run of file operations,
/// more than one [drain] gets through.
Future<void> _applyChoices(WidgetTester tester) async {
  await _tap(tester, find.widgetWithText(FilledButton, 'Apply'));
  for (var i = 0; i < 20 && find.text('Applying…').evaluate().isNotEmpty; i++) {
    await drain(tester);
  }
  expect(find.text('Applying…'), findsNothing);
  await drain(tester);
}

void main() {
  testWidgets('blocks at startup, shows both versions, applies per-item choices',
      (tester) async {
    final f = await _Fixture.create(tester, conflictedAtStart: true);
    expect(find.byType(ConflictScreen), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    expect(find.text('Our lunch'), findsOneWidget);
    expect(find.text('Their lunch'), findsOneWidget);
    expect(find.textContaining('Chase::Checking: -99 USD'), findsOneWidget);
    // Fields blank on both sides are left out.
    expect(find.text('Exchange rate'), findsNothing);

    expect(_apply(tester).onPressed, isNull);
    await _tap(tester, find.text('Our lunch'));
    expect(find.text('1 of 2 decided'), findsOneWidget);
    expect(_apply(tester).onPressed, isNull);
    await _tap(tester, find.text('Their bus'));
    await _applyChoices(tester);

    expect(find.byType(ConflictScreen), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    expect(await f.description(tester, 't1'), 'Our lunch');
    expect(await f.description(tester, 't2'), 'Their bus');
  });

  for (final (button, lunch) in [
    ('Keep all current', 'Our lunch'),
    ('Keep all from copy', 'Their lunch'),
  ]) {
    testWidgets('$button decides everything', (tester) async {
      final f = await _Fixture.create(tester, conflictedAtStart: true);
      await _tap(tester, find.text(button));
      expect(find.text('2 of 2 decided'), findsOneWidget);
      await _applyChoices(tester);
      expect(f.ledger.state, isA<LedgerReady>());
      expect(await f.description(tester, 't1'), lunch);
    });
  }

  testWidgets('a mid-session conflict takes over and closes pages and dialogs',
      (tester) async {
    final f = await _Fixture.create(tester, conflictedAtStart: false);
    final context = tester.element(find.byType(AppShell));
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('open page'))));
    await drain(tester);
    showDialog<void>(
        context: tester.element(find.text('open page')),
        builder: (_) => const AlertDialog(content: Text('open dialog')));
    await drain(tester);
    expect(find.text('open dialog'), findsOneWidget);

    await tester.runAsync(() async {
      await f.dropCopy();
      await f.ledger.sync();
    });
    await drain(tester);
    expect(find.byType(ConflictScreen), findsOneWidget);
    expect(find.text('open page', skipOffstage: false), findsNothing);
    expect(find.text('open dialog', skipOffstage: false), findsNothing);

    await _tap(tester, find.text('Keep all current'));
    await _applyChoices(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('open page'), findsNothing);
  });

  testWidgets('system back does not get past the screen', (tester) async {
    await _Fixture.create(tester, conflictedAtStart: true);
    await tester.binding.handlePopRoute();
    await drain(tester);
    expect(find.byType(ConflictScreen), findsOneWidget);
  });

  testWidgets('explains itself when the files changed underneath',
      (tester) async {
    final f = await _Fixture.create(tester, conflictedAtStart: true);
    await tester.runAsync(() async {
      final b = await _open('${f.root.path}/b');
      await b.save(_tx('t1', 'Newer lunch'));
      await b.dispose();
      await f.dropCopy();
    });
    await _tap(tester, find.text('Keep all from copy'));
    await _applyChoices(tester);

    expect(find.textContaining('The files changed'), findsOneWidget);
    expect(find.text('Newer lunch'), findsOneWidget);
    // The conflict that changed has to be decided again.
    expect(find.text('1 of 2 decided'), findsOneWidget);
  });

  testWidgets('a failed apply keeps the choices and shows the error',
      (tester) async {
    final f = await _Fixture.create(tester, conflictedAtStart: true);
    final conflicts = (f.ledger.state as LedgerConflicted).conflicts;
    await tester.pumpWidget(MaterialApp(
      home: ConflictScreen(
        conflicts: conflicts,
        accountPaths: const {},
        onResolve: (_) async => throw const FileSystemException('disk full'),
      ),
    ));
    await _tap(tester, find.text('Keep all current'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Apply'));
    await tester.pump();
    expect(find.textContaining('disk full'), findsOneWidget);
    expect(_apply(tester).onPressed, isNotNull);
  });

  testWidgets('stacks the versions on a phone without overflowing',
      (tester) async {
    await _Fixture.create(tester,
        conflictedAtStart: true, size: const Size(360, 740));
    expect(tester.getTopLeft(find.text('Our lunch')).dx,
        tester.getTopLeft(find.text('Their lunch', skipOffstage: false)).dx);
    expect(tester.takeException(), isNull);
  });

  test('versions that differ always show a difference', () {
    final base = _tx('t', 'x');
    for (final other in [
      base.copyWith(description: 'y'),
      base.copyWith(type: TransactionType.income),
      base.copyWith(date: DateTime(2026, 6, 1, 9)),
      base.copyWith(legs: base.legs.reversed.toList()),
      base.copyWith(metadata: {
        'exchangeRate': {'from': 'USD', 'to': 'EUR', 'rate': '0.9'}
      }),
      base.copyWith(metadata: {'note': 1}),
      base.copyWith(deleted: true),
    ]) {
      expect(conflictFields(other, const {}),
          isNot(conflictFields(base, const {})));
      expect(conflictFields(other, const {}).keys,
          conflictFields(base, const {}).keys);
    }
  });
}
