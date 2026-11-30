import 'dart:io';

import 'package:uuid/uuid.dart';

import '../../models/line_id.dart';
import '../storage/file_sync.dart';
import '../storage/jsonl_storable.dart';
import '../storage/jsonl_store.dart';

const _uuid = Uuid();
LineId _newLineId() => LineId.of(_uuid.v4());

/// Read-only view of a repository.
///
/// Exposed by `LedgerService` so external callers can query entities
/// without being able to mutate the underlying store directly. Writes
/// must go through service-level helpers (e.g. `LedgerService.save`)
/// so validation, chain-pointer maintenance, and aggregator updates can
/// be enforced uniformly.
abstract interface class ReadOnlyRepository<Id,
    T extends JsonlStorable<Id>> {
  /// Lazy newest-first stream of every entity (one per id, latest
  /// version). Includes soft-deleted ones. Lets callers (notably the
  /// query engine) reject non-matching rows without materializing the
  /// whole journal.
  Stream<T> streamAll();

  /// Eager convenience wrapper around [streamAll].
  Future<List<T>> getAll();

  /// Returns the latest version of the entity with [id], or null if no
  /// version was ever appended. Used by `LedgerService` to diff
  /// pre-save state against the just-saved version when pushing
  /// updates to maintained views.
  Future<T?> get(Id id);
}

/// Base repository over a [JsonlStore]. Dedups by id when reading and
/// maintains a single per-file append-chain on every write.
///
/// The store yields every line in reverse append order (newest first).
/// `getAll` walks that stream, keeping the first occurrence of each id —
/// since newest is first, that's the current state of every entity. The
/// returned list includes soft-deleted entries (deleted: true). Callers
/// who only want active entries should filter.
///
/// On `save`, the repository generates a fresh `lineId` and sets `prev` to
/// the lineId of the previous append in this file — regardless of which
/// entity id that append touched. Together, every append in a single file
/// forms one linear chain. The lookup uses a lazy in-memory tip cache warmed
/// from the file on first access.
///
/// This class is intended as an internal collaborator of `LedgerService`;
/// production code should not use the write methods directly — go through
/// the service so validation and later-phase hooks (1.8) apply.
class Repository<Id, T extends JsonlStorable<Id>>
    implements ReadOnlyRepository<Id, T> {
  final JsonlStore<Id, T> store;

  /// Most recent `lineId` in the file, or [LineId.first] if the file is
  /// empty. `null` means the cache has not been warmed yet; once warmed,
  /// this is always non-null (a fresh file warms to [LineId.first]).
  LineId? _tip;

  Repository(this.store);

  Future<LineId> _ensureTip() async {
    if (_tip != null) return _tip!;
    LineId tip = const LineId.first();
    await for (final entity in store.readReverse()) {
      // readReverse yields newest-first; the very first entry is the
      // file's current chain tip.
      if (entity.lineId == null) {
        throw StateError(
            'Corrupted repository file: persisted entry has no lineId');
      }
      tip = entity.lineId!;
      break;
    }
    _tip = tip;
    return tip;
  }

  @override
  Stream<T> streamAll() async* {
    final seen = <Id>{};
    await for (final entity in store.readReverse()) {
      if (seen.add(entity.id)) yield entity;
    }
  }

  @override
  Future<List<T>> getAll() => streamAll().toList();

  @override
  Future<T?> get(Id id) async {
    await for (final entity in store.readReverse()) {
      // readReverse yields newest-first; the first match is the latest
      // version of [id]. Bail as soon as we see it.
      if (entity.id == id) return entity;
    }
    return null;
  }

  /// The current tip `lineId` of this file (or [LineId.first] when empty).
  /// Used as the watermark when persisting maintained views.
  Future<LineId> currentTip() => _ensureTip();

  /// Raw append chain, newest-first, with no dedup — every version of every
  /// entity. Used by view catch-up, which replays appends one at a time.
  Stream<T> appendsReversed() => store.readReverse();

  /// Works out, without writing anything, how to fold this file's conflict
  /// copies into one linear chain. Null when there are no copies.
  ///
  /// Copies are folded in filename order, stopping at the first that conflicts:
  /// what "ours" means for the next copy depends on how that one is resolved,
  /// so later copies wait for the next plan.
  Future<MergePlan<Id, T>?> planMerge() async {
    final copies = await store.conflictCopies();
    if (copies.isEmpty) return null;

    var merged = await store.readForward();
    final folded = <File>[];
    var conflicts = <EntityConflict<Id, T>>[];
    for (final copy in copies) {
      final result = mergeChains<Id, T>(merged, copy.chain);
      merged = result.merged;
      conflicts = result.conflicts;
      folded.add(copy.file);
      if (conflicts.isNotEmpty) break;
    }
    return MergePlan._(this, merged, conflicts, folded);
  }

  Future<void> _applyMerge(
      MergePlan<Id, T> plan, Set<EntityConflict> keepOurs) async {
    final chain = [...plan.merged];
    for (final conflict in plan.conflicts) {
      if (!keepOurs.contains(conflict)) continue;
      // Theirs is the latest after the merge; append ours again to override.
      chain.add(conflict.ours.withChain(
          lineId: _newLineId(), prev: chain.last.lineId!) as T);
    }
    await store.writeAll(chain);
    _tip = chain.isEmpty ? const LineId.first() : chain.last.lineId;
    // Only once the merged file is safely in place. A crash before this is
    // harmless: merging the same copies again adds nothing.
    for (final file in plan._copies) {
      await store.deleteFile(file);
    }
  }

  Future<T> save(T entity) async {
    final prev = await _ensureTip();
    final lineId = _newLineId();
    final chained = entity.withChain(lineId: lineId, prev: prev) as T;
    await store.append(chained);
    _tip = lineId;
    return chained;
  }

  /// Soft-deletes by appending a new chained version with deleted=true.
  Future<T> delete(T entity) =>
      save(entity.withDeleted(DateTime.now()) as T);
}

/// A merge worked out by [Repository.planMerge] but not yet written.
class MergePlan<Id, T extends JsonlStorable<Id>> {
  final Repository<Id, T> _repository;

  /// The full merged chain, oldest first, with *theirs* as the latest version
  /// of every conflicting entity.
  final List<T> merged;

  /// Entities edited on both sides. Must be decided before [apply].
  final List<EntityConflict<Id, T>> conflicts;

  final List<File> _copies;

  MergePlan._(this._repository, this.merged, this.conflicts, this._copies);

  /// Rewrites the repository file with the merged chain, then deletes the
  /// copies it came from. Conflicts in [keepOurs] resolve to our version, all
  /// others to theirs.
  Future<void> apply(Set<EntityConflict> keepOurs) =>
      _repository._applyMerge(this, keepOurs);
}
