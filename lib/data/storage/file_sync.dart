import 'dart:convert';

import 'package:collection/collection.dart';

import '../../models/line_id.dart';
import 'jsonl_storable.dart';

/// An entity that was edited on *both* sides of a sync fork — i.e. neither
/// chain has seen the other's latest version of it.
///
/// [ours] is the version in the repository file, [theirs] the one in the
/// conflict copy. Which device wrote which depends on the sync service.
///
/// Two conflicts are equal when they pit the same two appends against each
/// other, so a conflict found again by a later scan equals the original.
class EntityConflict<Id, T extends JsonlStorable<Id>> {
  final Id id;
  final T ours;
  final T theirs;

  const EntityConflict({
    required this.id,
    required this.ours,
    required this.theirs,
  });

  @override
  bool operator ==(Object other) =>
      other is EntityConflict &&
      other.id == id &&
      other.ours.lineId == ours.lineId &&
      other.theirs.lineId == theirs.lineId;

  @override
  int get hashCode => Object.hash(id, ours.lineId, theirs.lineId);
}

/// Outcome of [mergeChains]: the single linearized [merged] chain plus any
/// [conflicts] (entities edited on both sides).
typedef ChainMergeResult<Id, T extends JsonlStorable<Id>> = ({
  List<T> merged,
  List<EntityConflict<Id, T>> conflicts,
});

/// Merges two divergent append-chains of the *same* repository file into one
/// linear chain — a rebase.
///
/// [ours] is kept as-is; the appends only [theirs] has are replayed on top, in
/// order, by rewriting each one's `prev` to chain onto the running tip. They
/// keep their original `lineId`s (UUIDs, so no collision), and appends [ours]
/// already has are skipped, so re-running a merge is a no-op.
///
/// State is reconstructed as latest-version-per-id, so every append survives.
/// An entity conflicts when each side's latest version is unknown to the other.
/// *Theirs* lands last in `merged`; the caller overrides that by appending
/// *ours* again. Both sides making the same change is not a conflict: there
/// would be nothing to choose between.
ChainMergeResult<Id, T> mergeChains<Id, T extends JsonlStorable<Id>>(
  List<T> ours,
  List<T> theirs,
) {
  final ourLines = {for (final e in ours) e.lineId};
  final theirLines = {for (final e in theirs) e.lineId};
  final incoming = [
    for (final e in theirs)
      if (!ourLines.contains(e.lineId)) e,
  ];

  final ourLatest = {for (final e in ours) e.id: e};
  final theirLatest = {for (final e in theirs) e.id: e};
  final conflicts = <EntityConflict<Id, T>>[];
  for (final id in {for (final e in incoming) e.id}) {
    final our = ourLatest[id];
    final their = theirLatest[id] as T;
    if (our == null ||
        theirLines.contains(our.lineId) ||
        ourLines.contains(their.lineId) ||
        _sameContent(our, their)) {
      continue;
    }
    conflicts.add(EntityConflict(id: id, ours: our, theirs: their));
  }

  final merged = <T>[...ours];
  var prev = merged.isEmpty ? const LineId.first() : merged.last.lineId!;
  for (final e in incoming) {
    merged.add(e.withChain(lineId: e.lineId!, prev: prev) as T);
    prev = e.lineId!;
  }

  return (merged: merged, conflicts: conflicts);
}

/// Bookkeeping that differs between any two appends, whatever they say.
const _bookkeeping = {'lineId', 'prev', 'createdAt', 'updatedAt'};

bool _sameContent(JsonlEntity a, JsonlEntity b) {
  // Through encode/decode so nested models compare as plain json.
  Object? content(JsonlEntity e) =>
      (jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>)
        ..removeWhere((key, _) => _bookkeeping.contains(key));
  return const DeepCollectionEquality().equals(content(a), content(b));
}
