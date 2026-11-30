import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/ledger_provider.dart';
import '../../services/ledger_state.dart';
import '../screens/conflict_screen.dart';

/// Replaces [child] with the [ConflictScreen] while the ledger has unresolved
/// sync conflicts.
///
/// Sits above the app's navigator (via `MaterialApp.builder`) so no pushed page
/// or dialog can stay on top of it. Dropping the navigator also closes those
/// pages: an open editor holds a version of its entity that the resolution may
/// be about to replace.
class ConflictGate extends ConsumerWidget {
  final Widget child;

  const ConflictGate({required this.child, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched for the rebuild only. The service is the authority: right after
    // it is replaced, the provider still holds the previous service's state.
    ref.watch(ledgerStateProvider);
    final service = ref.watch(ledgerProvider).value;
    final state = service?.state;
    if (service == null || state is! LedgerConflicted) return child;
    return Overlay.wrap(
      child: ConflictScreen(
        conflicts: state.conflicts,
        accountPaths: state.accountPaths,
        onResolve: (choices) async {
          final applied = await service.resolveConflicts(choices);
          if (service.state is LedgerReady) return null;
          return applied
              ? 'Saved. Another conflicting copy needs your decision.'
              : 'The files changed while you were choosing. '
                  'Please review the updated list.';
        },
      ),
    );
  }
}
