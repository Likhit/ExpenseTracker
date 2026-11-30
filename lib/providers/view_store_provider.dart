import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sembast/sembast_io.dart';

import '../app_info.dart';
import 'no_retry.dart';

part 'view_store_provider.g.dart';

/// The database holding the maintained views of every ledger folder used on
/// this device. A cache: deleting the file only costs a rebuild.
@Riverpod(keepAlive: true, retry: noRetry)
Future<Database> viewDatabase(Ref ref) async {
  final dir = await getApplicationSupportDirectory();
  final appDir = Directory('${dir.path}/$appName');
  await appDir.create(recursive: true);
  final db = await databaseFactoryIo.openDatabase('${appDir.path}/views.db');
  ref.onDispose(db.close);
  return db;
}
