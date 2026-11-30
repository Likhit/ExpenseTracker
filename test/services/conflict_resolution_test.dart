import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/data/storage/jsonl_storable.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/ledger_state.dart';
import 'package:expense_tracker/services/seed_currencies.dart';

void main() {
  late Directory root;
  late Directory dirA;
  final now = DateTime.utc(2026, 6, 1);

  const files = ['accounts', 'categories', 'currencies', 'transactions'];

  Transaction tx(String id, String description, {String amount = '10'}) =>
      Transaction(
        id: TransactionId(id),
        date: now,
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
        createdAt: now,
      );

  Account account(String path) => Account(
      id: const AccountId('chase'),
      path: path,
      type: AccountType.asset,
      createdAt: now);

  Category category(String path) => Category(
      id: const CategoryId('c'),
      path: CategoryPath(path),
      parentType: TransactionType.expense,
      createdAt: now);

  Currency currency(String name) => Currency(
      id: const CurrencyId('cur'),
      code: const CurrencyCode('USD'),
      name: name,
      type: CurrencyType.fiat,
      createdAt: now);

  Future<LedgerService> open(Directory dir) async {
    final ledger = await LedgerService.create(
      accountsPath: '${dir.path}/accounts.jsonl',
      categoriesPath: '${dir.path}/categories.jsonl',
      currenciesPath: '${dir.path}/currencies.jsonl',
      transactionsPath: '${dir.path}/transactions.jsonl',
    );
    addTearDown(ledger.dispose);
    return ledger;
  }

  Map<String, String> snapshot() => {
        for (final f in dirA.listSync().whereType<File>())
          f.uri.pathSegments.last: f.readAsStringSync(),
      };

  void restore(Map<String, String> contents, bool Function(String) which) {
    for (final MapEntry(:key, :value) in contents.entries) {
      if (which(key)) File('${dirA.path}/$key').writeAsStringSync(value);
    }
  }

  Future<LedgerService> openConflicted({int conflicts = 1}) async {
    final ledger = await open(dirA);
    expect((ledger.state as LedgerConflicted).conflicts, hasLength(conflicts));
    return ledger;
  }

  Future<bool> resolveAll(LedgerService ledger, ConflictChoice choice) =>
      ledger.resolveConflicts({
        for (final c in (ledger.state as LedgerConflicted).conflicts) c: choice,
      });

  Future<void> saveAll(LedgerService l, List<JsonlEntity> entities) async {
    for (final e in entities) {
      await l.save(e);
    }
  }

  // Leaves dirA holding [shared] + [ours], plus one set of conflict copies
  // holding [shared] + each entry of [theirs].
  Future<void> fork({
    required List<JsonlEntity> shared,
    required List<JsonlEntity> ours,
    required List<List<JsonlEntity>> theirs,
  }) async {
    final a = await open(dirA);
    await saveAll(a, shared);
    final base = snapshot();
    await saveAll(a, ours);
    for (final (i, edits) in theirs.indexed) {
      final dirB = Directory('${root.path}/b$i')..createSync();
      for (final MapEntry(:key, :value) in base.entries) {
        File('${dirB.path}/$key').writeAsStringSync(value);
      }
      final b = await open(dirB);
      await saveAll(b, edits);
      for (final name in files) {
        final file = File('${dirB.path}/$name.jsonl');
        if (file.existsSync()) {
          file.copySync('${dirA.path}/$name (${i + 1}).jsonl');
        }
      }
    }
  }

  Future<void> forkOneTransaction() => fork(
        shared: [tx('t1', 'base')],
        ours: [tx('t1', 'ours', amount: '15')],
        theirs: [
          [tx('t1', 'theirs', amount: '99'), tx('t2', 'also theirs')],
        ],
      );

  Iterable<String> copies() =>
      snapshot().keys.where((name) => name.contains('('));

  Future<String?> description(LedgerService l, String id) async =>
      (await l.transactions.get(TransactionId(id)))?.description;

  setUp(() {
    root = Directory.systemTemp.createTempSync('conflict_');
    dirA = Directory('${root.path}/a')..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  group('while conflicted', () {
    test('nothing on disk changes, across restarts and repeated syncs',
        () async {
      await forkOneTransaction();
      final before = snapshot();

      final first = await openConflicted();
      final conflict = (first.state as LedgerConflicted).conflicts.single;
      await first.sync();
      expect((first.state as LedgerConflicted).conflicts, [conflict]);
      expect(snapshot(), before);

      final restarted = await openConflicted();
      expect((restarted.state as LedgerConflicted).conflicts, [conflict]);
      expect(snapshot(), before);
    });

    test('built-in accounts and currency seeds are not written', () async {
      await forkOneTransaction();
      File('${dirA.path}/accounts.jsonl').deleteSync();
      for (final name in copies().where((n) => n.startsWith('acc')).toList()) {
        File('${dirA.path}/$name').deleteSync();
      }
      final before = snapshot();

      final ledger = await openConflicted();
      await seedDefaultCurrenciesIfEmpty(ledger);
      expect(snapshot(), before);

      await resolveAll(ledger, ConflictChoice.ours);
      expect(await ledger.accounts.get(Account.expenseId), isNotNull);
    });

    test('save and delete are rejected', () async {
      await forkOneTransaction();
      final ledger = await openConflicted();
      await expectLater(ledger.save(tx('t9', 'x')), throwsStateError);
      await expectLater(ledger.delete(tx('t1', 'x')), throwsStateError);
    });

    test('a save queued behind the sync that finds the conflict is rejected',
        () async {
      final ledger = await open(dirA);
      await ledger.save(tx('t1', 'base'));
      final dirB = Directory('${root.path}/b')..createSync();
      for (final MapEntry(:key, :value) in snapshot().entries) {
        File('${dirB.path}/$key').writeAsStringSync(value);
      }
      await ledger.save(tx('t1', 'ours'));
      final b = await open(dirB);
      await b.save(tx('t1', 'theirs'));
      File('${dirB.path}/transactions.jsonl')
          .copySync('${dirA.path}/transactions (1).jsonl');

      final sync = ledger.sync();
      final save = expectLater(ledger.save(tx('t9', 'x')), throwsStateError);
      await sync;
      await save;
    });
  });

  test('a save queued behind a clean merge is not lost', () async {
    await fork(
      shared: [tx('t1', 'base')],
      ours: [tx('t2', 'ours')],
      theirs: [
        [tx('t3', 'theirs')],
      ],
    );
    final hidden = {for (final n in copies()) n: snapshot()[n]!};
    for (final name in hidden.keys) {
      File('${dirA.path}/$name').deleteSync();
    }
    final ledger = await open(dirA);
    restore(hidden, (_) => true);

    await Future.wait([ledger.sync(), ledger.save(tx('t4', 'queued'))]);
    final ids = (await ledger.transactions.getAll()).map((t) => t.id.value);
    expect(ids.toSet(), {'t1', 't2', 't3', 't4'});
  });

  group('resolving', () {
    for (final choice in ConflictChoice.values) {
      test('${choice.name} survives a restart and removes the copies',
          () async {
        await forkOneTransaction();
        final ledger = await openConflicted();
        expect(await resolveAll(ledger, choice), isTrue);
        expect(ledger.state, isA<LedgerReady>());
        expect(copies(), isEmpty);

        final restarted = await open(dirA);
        expect(restarted.state, isA<LedgerReady>());
        expect(await description(restarted, 't1'), choice.name);
        expect(await description(restarted, 't2'), 'also theirs');
      });
    }

    test('an incomplete resolution writes nothing', () async {
      await fork(
        shared: [tx('t1', 'base'), tx('t2', 'base')],
        ours: [tx('t1', 'ours'), tx('t2', 'ours')],
        theirs: [
          [tx('t1', 'theirs'), tx('t2', 'theirs')],
        ],
      );
      final ledger = await openConflicted(conflicts: 2);
      final before = snapshot();
      final first = (ledger.state as LedgerConflicted).conflicts.first;
      await expectLater(
        ledger.resolveConflicts({first: ConflictChoice.ours}),
        throwsArgumentError,
      );
      expect(snapshot(), before);
      expect(ledger.state, isA<LedgerConflicted>());
    });

    test('mixed choices apply per conflict', () async {
      await fork(
        shared: [tx('t1', 'base'), tx('t2', 'base')],
        ours: [tx('t1', 'ours'), tx('t2', 'ours')],
        theirs: [
          [tx('t1', 'theirs'), tx('t2', 'theirs')],
        ],
      );
      final ledger = await openConflicted(conflicts: 2);
      await ledger.resolveConflicts({
        for (final c in (ledger.state as LedgerConflicted).conflicts)
          c: c.id == const TransactionId('t1')
              ? ConflictChoice.ours
              : ConflictChoice.theirs,
      });
      expect(await description(ledger, 't1'), 'ours');
      expect(await description(ledger, 't2'), 'theirs');
    });

    test('is refused when the files changed since the conflict was found',
        () async {
      await forkOneTransaction();
      final stale = await openConflicted();
      final other = await openConflicted();
      // A third version replaces the copy's: same entity, different append.
      final copy = File('${dirA.path}/transactions (1).jsonl');
      final lines = copy.readAsLinesSync();
      copy.writeAsStringSync('${lines.first}\n');
      final dirC = Directory('${root.path}/c')..createSync();
      File('${dirC.path}/transactions.jsonl')
          .writeAsStringSync('${lines.first}\n');
      final c = await open(dirC);
      await c.save(tx('t1', 'third'));
      File('${dirC.path}/transactions.jsonl').copySync(copy.path);
      final before = snapshot();

      expect(await resolveAll(stale, ConflictChoice.ours), isFalse);
      expect(snapshot(), before);
      final updated = (stale.state as LedgerConflicted).conflicts.single;
      expect((updated.theirs as Transaction).description, 'third');
      expect(await resolveAll(other, ConflictChoice.ours), isFalse);
    });

    test('two conflicting copies are decided one after the other', () async {
      await fork(
        shared: [tx('t1', 'base')],
        ours: [tx('t1', 'ours')],
        theirs: [
          [tx('t1', 'second')],
          [tx('t1', 'third')],
        ],
      );
      final ledger = await openConflicted();
      expect(await resolveAll(ledger, ConflictChoice.ours), isTrue);

      final next = (ledger.state as LedgerConflicted).conflicts.single;
      expect((next.ours as Transaction).description, 'ours');
      expect((next.theirs as Transaction).description, 'third');
      await resolveAll(ledger, ConflictChoice.ours);
      expect(ledger.state, isA<LedgerReady>());
      expect(await description(ledger, 't1'), 'ours');
      expect(copies(), isEmpty);
    });

    test('maintained views match a fresh query afterwards', () async {
      for (final choice in ConflictChoice.values) {
        dirA.deleteSync(recursive: true);
        dirA.createSync();
        for (final d in root.listSync().whereType<Directory>()) {
          if (d.path != dirA.path) d.deleteSync(recursive: true);
        }
        await forkOneTransaction();
        final ledger = await openConflicted();
        final view = await ledger.register(name: 'v');
        await resolveAll(ledger, choice);
        final fresh = await ledger.query(view.filter);
        expect(view.result.stats.count, fresh.stats.count);
        expect(view.result.stats.sumByCurrency, fresh.stats.sumByCurrency);
      }
    });
  });

  group('every entity type', () {
    final cases = <String, (JsonlEntity, JsonlEntity, JsonlEntity)>{
      'account': (account('A'), account('A::Ours'), account('A::Theirs')),
      'category': (category('C'), category('C::Ours'), category('C::Theirs')),
      'currency': (currency('n'), currency('ours'), currency('theirs')),
      'edit vs delete': (
        tx('t1', 'base'),
        tx('t1', 'ours'),
        tx('t1', 'base').withDeleted(now),
      ),
    };
    for (final MapEntry(key: name, value: (base, ours, theirs))
        in cases.entries) {
      for (final choice in ConflictChoice.values) {
        test('$name, keeping ${choice.name}', () async {
          await fork(shared: [base], ours: [ours], theirs: [
            [theirs],
          ]);
          final ledger = await openConflicted();
          await resolveAll(ledger, choice);

          final again = await open(dirA);
          final stored = <JsonlEntity>[
            ...await again.accounts.getAll(),
            ...await again.categories.getAll(),
            ...await again.currencies.getAll(),
            ...await again.transactions.getAll(),
          ].map((e) => e.toJson()..removeWhere((k, _) => k == 'lineId' || k == 'prev'));
          final want = (choice == ConflictChoice.ours ? ours : theirs).toJson()
            ..removeWhere((k, _) => k == 'lineId' || k == 'prev');
          expect(stored.map((e) => '$e'), contains('$want'));
        });
      }
    }

    test('built-in accounts created separately on two devices do not conflict',
        () async {
      await open(dirA);
      final dirB = Directory('${root.path}/b')..createSync();
      await open(dirB);
      File('${dirB.path}/accounts.jsonl')
          .copySync('${dirA.path}/accounts (1).jsonl');
      expect((await open(dirA)).state, isA<LedgerReady>());
    });

    test('account names from the conflict copy are available', () async {
      await fork(
        shared: [tx('t1', 'base')],
        ours: [tx('t1', 'ours')],
        theirs: [
          [account('Only::InCopy'), tx('t1', 'theirs')],
        ],
      );
      final state = (await openConflicted()).state as LedgerConflicted;
      expect(state.accountPaths[const AccountId('chase')], 'Only::InCopy');
    });
  });

  group('crash while applying', () {
    // Two conflicting files, so there is a step between them.
    Future<Map<String, String>> forkTwoFiles() async {
      await fork(
        shared: [account('A'), tx('t1', 'base')],
        ours: [account('A::Ours'), tx('t1', 'ours')],
        theirs: [
          [account('A::Theirs'), tx('t1', 'theirs')],
        ],
      );
      return snapshot();
    }

    test('after writing a merged file, before deleting its copy', () async {
      final before = await forkTwoFiles();
      await resolveAll(
          await openConflicted(conflicts: 2), ConflictChoice.ours);
      final resolved = snapshot();
      restore(before, (name) => name.contains('('));

      final restarted = await open(dirA);
      expect(restarted.state, isA<LedgerReady>());
      expect(snapshot(), resolved);
    });

    test('between two files, only the second is asked again', () async {
      final before = await forkTwoFiles();
      await resolveAll(
          await openConflicted(conflicts: 2), ConflictChoice.ours);
      restore(before, (name) => name.startsWith('transactions'));

      final restarted = await openConflicted();
      expect((await restarted.accounts.get(const AccountId('chase')))!.path,
          'A::Ours');
      await resolveAll(restarted, ConflictChoice.theirs);
      expect(await description(restarted, 't1'), 'theirs');
    });

    test('while writing the temp file', () async {
      final before = await forkTwoFiles();
      restore({'transactions.jsonl.tmp': '{"half'}, (_) => true);

      final restarted = await openConflicted(conflicts: 2);
      expect(snapshot()..remove('transactions.jsonl.tmp'), before);
      await resolveAll(restarted, ConflictChoice.theirs);
      expect(snapshot().keys, isNot(contains('transactions.jsonl.tmp')));
      expect(await description(restarted, 't1'), 'theirs');
    });
  });
}
