import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/settings_provider.dart';
import '../services/sync_folder_check.dart';

/// Opens the platform's folder picker; null when cancelled. A provider so tests
/// can stand in for the platform.
final folderPickerProvider = Provider<Future<String?> Function()>(
  (ref) => () {
    // pickDirectory() returns a content:// URI on Android, which JsonlStore
    // can't open yet (Phase 2.13).
    // ignore: deprecated_member_use
    return FilePicker.getDirectoryPath(dialogTitle: 'Choose a sync folder');
  },
);

/// Checks that a picked folder is usable; see [checkSyncFolder].
final folderCheckProvider =
    Provider<Future<void> Function(String)>((ref) => checkSyncFolder);

/// Lets the user pick a sync folder and saves it — only once it's known to
/// work, because the ledger can't open without it. Explains itself otherwise.
/// Returns whether a folder was saved.
Future<bool> chooseSyncFolder(BuildContext context, WidgetRef ref) async {
  final check = ref.read(folderCheckProvider);
  final settings = ref.read(settingsProvider.notifier);
  final navigator = Navigator.of(context, rootNavigator: true);

  final picked = await ref.read(folderPickerProvider)();
  if (picked == null) return false;
  try {
    await check(picked);
  } on UnusableFolder catch (e) {
    if (navigator.mounted) {
      await showDialog<void>(
        context: navigator.context,
        builder: (context) => AlertDialog(
          title: const Text("Can't use this folder"),
          content: Text('${e.message}\n\nYour current folder is unchanged.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
    return false;
  }
  await settings.setSyncFolder(picked);
  return true;
}
