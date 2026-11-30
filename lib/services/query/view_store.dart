import 'package:sembast/sembast.dart';

import '../../models/line_id.dart';
import 'ledger_filter.dart';
import 'ledger_group.dart';
import 'ledger_stats.dart';
import 'ledger_view.dart';

/// Persists each [LedgerView] to a sembast database so views survive restarts
/// without replaying the whole journal.
///
/// Per view name it stores one record:
/// - the view's **config** (`filter`, `groupBy`, `template`) so a restored
///   snapshot can be checked against what the caller now asks for — a view's
///   identity is its name *and* its config, and the two can drift across app
///   versions;
/// - the serialized stats **tree** (rows are not persisted — restored leaves
///   carry a [Checkpoint]);
/// - a **watermark**: the transactions-journal tip [LineId] at snapshot time.
///
/// A snapshot is restored only when its config matches the requested view and
/// its watermark is still in the journal (see `LedgerService.register`).
///
/// The caller owns the [Database] (file-backed in production, in-memory in
/// tests), keeping this layer independent of the sembast factory choice.
class ViewStore {
  final Database _db;
  final StoreRef<String, Map<String, Object?>> _views;

  /// [ledger] keeps the views of different ledgers in one database apart.
  ViewStore(this._db, {String ledger = ''})
      : _views = stringMapStoreFactory.store('views:$ledger');

  /// Writes [view]'s config, current tree, and [watermark], replacing any
  /// previous snapshot for its name.
  Future<void> save(LedgerView view, LineId watermark) =>
      _views.record(view.name).put(_db, {
        'watermark': watermark.toJson(),
        'filter': view.filter.toJson(),
        'groupBy': [for (final dim in view.groupBy) dim.toJson()],
        'template': view.template.toJson(),
        'tree': view.result.toJson(),
      });

  /// The persisted view named [name] (config + restored tree) together with
  /// the journal [watermark] it reflects, or null if there is none this version
  /// of the app can read. The caller checks the config against what it's
  /// registering before trusting the restored tree.
  Future<({LedgerView view, LineId watermark})?> load(String name) async {
    final record = await _views.record(name).get(_db);
    if (record == null) return null;
    try {
      return _decode(name, record);
    } catch (_) {
      // Only a cache: whatever is wrong with it, the journal can replace it.
      return null;
    }
  }

  ({LedgerView view, LineId watermark}) _decode(
      String name, Map<String, Object?> record) {
    final view = LedgerView(
      name: name,
      filter:
          LedgerFilter.fromJson((record['filter'] as Map).cast<String, dynamic>()),
      groupBy: [
        for (final dim in record['groupBy'] as List)
          GroupDimension.fromJson((dim as Map).cast<String, dynamic>()),
      ],
      template:
          Stats.fromJson((record['template'] as Map).cast<String, Object?>()),
    )..restore(QueryResult.fromJson(
        (record['tree'] as Map).cast<String, Object?>()));
    return (
      view: view,
      watermark:
          LineId.fromJson((record['watermark'] as Map).cast<String, dynamic>()),
    );
  }
}
