import 'package:flutter/foundation.dart' hide Category;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../app_info.dart';
import '../models/account.dart';
import '../models/category.dart';
import '../models/currency.dart';
import '../models/transaction.dart';
import '../services/ledger_service.dart';
import '../services/ledger_state.dart';
import '../services/query/ledger_query.dart';
import '../services/query/ledger_stats.dart';
import '../services/query/view_store.dart';
import '../services/seed_currencies.dart';
import '../services/standard_views.dart';
import 'no_retry.dart';
import 'settings_provider.dart';
import 'view_store_provider.dart';

part 'ledger_provider.g.dart';

/// The single [LedgerService] for the app. Async because `create()` opens
/// JSONL files and runs the startup sync; `keepAlive` because it's the root
/// service that the UI keeps watching for its entire lifetime.
///
/// The JSONL files live in the user's chosen sync folder when set, else under
/// an app-named subdirectory of the documents dir. We watch *only* the sync
/// folder via [Settings.selectAsync] so unrelated settings changes (theme,
/// default currency) don't rebuild the whole ledger — only repointing the sync
/// folder does.
@Riverpod(keepAlive: true, retry: noRetry)
Future<LedgerService> ledger(Ref ref) async {
  final syncFolder =
      await ref.watch(settingsProvider.selectAsync((s) => s.syncFolder));
  final String appDir;
  if (syncFolder != null) {
    appDir = syncFolder;
  } else {
    // Scope our JSONL files under an app-named subdirectory so we don't litter
    // the user's documents root. JsonlStore creates parents on first write.
    final dir = await getApplicationDocumentsDirectory();
    appDir = '${dir.path}/$appName';
  }
  final service = await LedgerService.create(
    accountsPath: '$appDir/accounts.jsonl',
    categoriesPath: '$appDir/categories.jsonl',
    currenciesPath: '$appDir/currencies.jsonl',
    transactionsPath: '$appDir/transactions.jsonl',
    viewStore: await _viewStore(ref, appDir),
  );
  await registerStandardViews(service);
  // Seed common fiats + crypto on a truly empty ledger — see
  // `seedDefaultCurrenciesIfEmpty` for the no-op-on-existing-state contract.
  await seedDefaultCurrenciesIfEmpty(service);
  ref.onDispose(service.dispose);
  return service;
}

/// Null when the cache can't be opened: views then live in memory only.
Future<ViewStore?> _viewStore(Ref ref, String folder) async {
  try {
    return ViewStore(await ref.watch(viewDatabaseProvider.future),
        ledger: folder);
  } catch (e) {
    debugPrint('Views will not be saved: $e');
    return null;
  }
}

/// Latest [LedgerState], refreshed on every change the engine emits — so the
/// UI can switch to the conflict screen the moment a sync surfaces conflicts.
@riverpod
Stream<LedgerState> ledgerState(Ref ref) async* {
  final service = await ref.watch(ledgerProvider.future);
  yield service.state;
  await for (final _ in service.changes) {
    yield service.state;
  }
}

/// Latest active accounts. Emits an initial value and re-emits whenever the
/// engine's [LedgerService.changes] fires (a write completed).
@riverpod
Stream<List<Account>> accounts(Ref ref) =>
    liveRead(ref, (s) => s.accounts.getAll());

@riverpod
Stream<List<Category>> categories(Ref ref) =>
    liveRead(ref, (s) => s.categories.getAll());

@riverpod
Stream<List<Currency>> currencies(Ref ref) =>
    liveRead(ref, (s) => s.currencies.getAll());

@riverpod
Stream<List<Transaction>> transactions(Ref ref) =>
    liveRead(ref, (s) => s.transactions.getAll());

/// The result of [query], recomputed on every change.
@riverpod
Stream<QueryResult> ledgerQuery(Ref ref, LedgerQuery query) =>
    liveRead(ref, (s) => s.query(query.filter, groupBy: query.groupBy));

/// Shared "yield once, then yield again on every change" helper for the
/// read-side providers. Keeps each provider to one line.
Stream<T> liveRead<T>(
  Ref ref,
  Future<T> Function(LedgerService) read,
) async* {
  final service = await ref.watch(ledgerProvider.future);
  yield await read(service);
  await for (final _ in service.changes) {
    yield await read(service);
  }
}

/// Yields [read] of a standard view now and whenever the view changes. The tree
/// is mutated in place, so [read] must copy out what it needs.
Stream<T> liveView<T>(
  Ref ref,
  StandardView view,
  T Function(QueryResult) read,
) async* {
  final service = await ref.watch(ledgerProvider.future);
  final live = service.viewResult(view.name);
  yield read(live.result);
  await for (final _ in live.changes) {
    yield read(live.result);
  }
}
