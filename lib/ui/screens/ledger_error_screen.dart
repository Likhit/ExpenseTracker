import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/ledger_provider.dart';
import '../../providers/settings_provider.dart';
import '../sync_folder_picker.dart';

/// Shown when the ledger can't be opened. The sync folder is remembered across
/// restarts, so this has to offer ways out of a bad one.
class LedgerErrorScreen extends ConsumerWidget {
  final Object error;

  const LedgerErrorScreen({required this.error, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value;
    final folder = settings?.syncFolder;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline,
                    size: 56, color: theme.colorScheme.error),
                const SizedBox(height: 16),
                Text("Your data couldn't be opened",
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center),
                const SizedBox(height: 8),
                if (folder != null)
                  Text('Sync folder: $folder', textAlign: TextAlign.center),
                const SizedBox(height: 8),
                SelectableText('$error',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () {
                        // Whichever failed: opening the ledger, or reading the
                        // settings that say where it is.
                        if (settings == null) {
                          ref.invalidate(settingsStoreProvider);
                        }
                        ref.invalidate(ledgerProvider);
                      },
                      child: const Text('Try again'),
                    ),
                    if (settings != null)
                      OutlinedButton(
                        onPressed: () async {
                          // Picking the same folder again changes no setting,
                          // so ask for the reload explicitly.
                          final container =
                              ProviderScope.containerOf(context, listen: false);
                          if (await chooseSyncFolder(context, ref)) {
                            container.invalidate(ledgerProvider);
                          }
                        },
                        child: const Text('Choose another folder'),
                      ),
                    if (folder != null)
                      OutlinedButton(
                        onPressed: () => ref
                            .read(settingsProvider.notifier)
                            .setSyncFolder(null),
                        child: const Text('Use local only'),
                      ),
                  ],
                ),
                if (folder != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Switching does not delete or move the files in the sync '
                    'folder.',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
