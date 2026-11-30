import 'dart:io';

/// Why a folder can't hold the ledger. [message] is shown to the user.
class UnusableFolder implements Exception {
  final String message;
  const UnusableFolder(this.message);

  @override
  String toString() => message;
}

/// Throws [UnusableFolder] unless everything the ledger does with its files
/// works in the existing folder at [path]: list, write, read, rename, delete.
///
/// Leaves nothing behind. Gives up after [timeout], since a folder backed by a
/// network mount can block indefinitely.
Future<void> checkSyncFolder(
  String path, {
  Duration timeout = const Duration(seconds: 10),
}) =>
    _check(path).timeout(timeout,
        onTimeout: () =>
            throw const UnusableFolder('The folder is not responding.'));

Future<void> _check(String path) async {
  final dir = Directory(path);
  final name = '$path/.expense_tracker_check_'
      '${DateTime.now().microsecondsSinceEpoch}';
  final file = File(name);
  final renamed = File('$name.renamed');
  try {
    // Deliberately not created: a picked folder exists, so a missing one means
    // the picker handed back a path that isn't real.
    if (!await dir.exists()) {
      throw const UnusableFolder(
          'The app has no direct access to this folder. Cloud folders such as '
          'Google Drive are not supported on Android yet.');
    }
    await file.writeAsString('check', flush: true);
    await file.rename(renamed.path);
    if (await renamed.readAsString() != 'check') {
      throw const UnusableFolder('Files in this folder do not read back.');
    }
    final listed = await dir.list().any((e) => e.path == renamed.path);
    if (!listed) {
      throw const UnusableFolder('Files in this folder cannot be listed.');
    }
  } on FileSystemException catch (e) {
    throw UnusableFolder(
        'The app cannot use this folder (${e.osError?.message ?? e.message}).');
  } finally {
    for (final f in [file, renamed]) {
      try {
        if (await f.exists()) await f.delete();
      } on FileSystemException {
        // Best effort; the check's own outcome matters more.
      }
    }
  }
}
