import '../data/storage/file_sync.dart';
import '../models/ids.dart';

/// Whether the ledger is accepting writes or waiting for a sync conflict to be
/// resolved.
///
/// When [LedgerService.sync] finds entities edited on both sides of a fork it
/// writes nothing and leaves the ledger [LedgerConflicted]; writes are rejected
/// until [LedgerService.resolveConflicts] returns it to [LedgerReady].
sealed class LedgerState {
  const LedgerState();
}

/// Normal operation — writes are accepted.
class LedgerReady extends LedgerState {
  const LedgerReady();
}

/// A merge found [conflicts] (entities edited on both sides). Writes are
/// rejected until they're resolved; reads still show the unmerged files.
class LedgerConflicted extends LedgerState {
  /// Heterogeneous across repositories (account/category/currency/transaction).
  final List<EntityConflict> conflicts;

  /// Every account's path as of the pending merge, for describing the legs of
  /// conflicting transactions.
  final Map<AccountId, String> accountPaths;

  const LedgerConflicted(this.conflicts, {this.accountPaths = const {}});
}

/// Per-conflict resolution: keep our version or theirs.
enum ConflictChoice { ours, theirs }
