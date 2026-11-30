import 'dart:io';

import 'package:expense_tracker/services/sync_folder_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('folder_check_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('accepts a working folder and leaves nothing behind', () async {
    File('${dir.path}/transactions.jsonl').writeAsStringSync('{}\n');
    await checkSyncFolder(dir.path);
    expect(dir.listSync().map((e) => e.uri.pathSegments.last),
        ['transactions.jsonl']);
  });

  test('rejects a path that does not exist, without creating it', () async {
    final missing = '${dir.path}/acc=1;doc=encoded=abc';
    await expectLater(
        checkSyncFolder(missing), throwsA(isA<UnusableFolder>()));
    expect(Directory(missing).existsSync(), isFalse);
  });

  test('rejects a folder that cannot be written', () async {
    Process.runSync('chmod', ['500', dir.path]);
    addTearDown(() => Process.runSync('chmod', ['700', dir.path]));
    await expectLater(
        checkSyncFolder(dir.path), throwsA(isA<UnusableFolder>()));
  }, skip: Platform.environment['USER'] == 'root' || Platform.isWindows);

  test('gives up on a folder that does not respond', () async {
    await expectLater(checkSyncFolder(dir.path, timeout: Duration.zero),
        throwsA(isA<UnusableFolder>()));
    // Let the abandoned check clean up before the folder is removed.
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
}
