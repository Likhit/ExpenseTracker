import 'dart:io';

import 'package:expense_tracker/app.dart';
import 'package:expense_tracker/providers/ledger_provider.dart';
import 'package:expense_tracker/providers/settings_provider.dart';
import 'package:expense_tracker/services/app_settings.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/settings_store.dart';
import 'package:expense_tracker/services/standard_views.dart';
import 'package:expense_tracker/services/sync_folder_check.dart';
import 'package:expense_tracker/ui/screens/ledger_error_screen.dart';
import 'package:expense_tracker/ui/screens/loading_screen.dart';
import 'package:expense_tracker/ui/screens/settings_screen.dart';
import 'package:expense_tracker/ui/sync_folder_picker.dart';
import 'package:expense_tracker/ui/widgets/app_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late Directory root;
  late SettingsStore store;
  late int attempts;
  // Folders the ledger opens in; anything else fails like an unreachable one.
  late Set<String?> working;
  String? picked;

  // Opening a ledger is a long run of file operations, more than one [drain]
  // gets through.
  Future<void> settle(WidgetTester tester) async {
    await drain(tester);
    for (var i = 0;
        i < 20 && find.byType(LoadingScreen).evaluate().isNotEmpty;
        i++) {
      await drain(tester);
    }
    expect(find.byType(LoadingScreen), findsNothing);
  }

  Future<void> pumpApp(WidgetTester tester, {String? syncFolder}) async {
    attempts = 0;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('ledger_error_');
      store = await memorySettingsStore(
          AppSettings(onboardingComplete: true, syncFolder: syncFolder));
    });
    addTearDown(() => root.delete(recursive: true));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWith((ref) async => store),
        folderPickerProvider.overrideWithValue(() async => picked),
        folderCheckProvider.overrideWithValue((path) async {
          if (!working.contains(path)) throw const UnusableFolder('No access.');
        }),
        ledgerProvider.overrideWith((ref) async {
          final folder = await ref
              .watch(settingsProvider.selectAsync((s) => s.syncFolder));
          attempts++;
          if (!working.contains(folder)) {
            throw const FileSystemException('Creation failed');
          }
          final service = await LedgerService.create(
            accountsPath: '${root.path}/accounts.jsonl',
            categoriesPath: '${root.path}/categories.jsonl',
            currenciesPath: '${root.path}/currencies.jsonl',
            transactionsPath: '${root.path}/transactions.jsonl',
          );
          await registerStandardViews(service);
          ref.onDispose(service.dispose);
          return service;
        }),
      ],
      child: const ExpenseTrackerApp(),
    ));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await settle(tester);
  }

  Future<String?> savedFolder(WidgetTester tester) async =>
      (await tester.runAsync(() => store.load()))!.syncFolder;

  testWidgets('a failure shows at once instead of retrying behind a spinner',
      (tester) async {
    working = {null};
    await pumpApp(tester, syncFolder: '/bad');
    expect(find.byType(LedgerErrorScreen), findsOneWidget);
    expect(find.text('Sync folder: /bad'), findsOneWidget);
    expect(find.textContaining('Creation failed'), findsOneWidget);
    expect(attempts, 1);
  });

  testWidgets('Use local only recovers and is remembered', (tester) async {
    working = {null};
    await pumpApp(tester, syncFolder: '/bad');
    await tap(tester, 'Use local only');
    expect(find.byType(AppShell), findsOneWidget);
    expect(await savedFolder(tester), isNull);
  });

  testWidgets('Choose another folder recovers', (tester) async {
    working = {'/good'};
    picked = '/good';
    await pumpApp(tester, syncFolder: '/bad');
    await tap(tester, 'Choose another folder');
    expect(find.byType(AppShell), findsOneWidget);
    expect(await savedFolder(tester), '/good');
  });

  testWidgets('Choosing the same folder again retries it', (tester) async {
    working = {};
    picked = '/flaky';
    await pumpApp(tester, syncFolder: '/flaky');
    working = {'/flaky'};
    await tap(tester, 'Choose another folder');
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('Try again recovers once the folder is back', (tester) async {
    working = {};
    await pumpApp(tester, syncFolder: '/usb');
    working = {'/usb'};
    await tap(tester, 'Try again');
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('without a sync folder there is nothing to fall back to',
      (tester) async {
    working = {};
    await pumpApp(tester);
    expect(find.text('Use local only'), findsNothing);
    expect(find.text('Choose another folder'), findsOneWidget);
  });

  testWidgets('an unusable folder is explained and not saved', (tester) async {
    working = {'/current'};
    picked = '/storage/emulated/0/acc=1;doc=encoded=abc';
    await pumpApp(tester, syncFolder: '/current');
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar).evaluate().isEmpty
            ? find.byType(NavigationRail)
            : find.byType(NavigationBar),
        matching: find.text('Settings')));
    await drain(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tap(tester, 'Sync folder');
    await tap(tester, 'Choose sync folder…');

    expect(find.text("Can't use this folder"), findsOneWidget);
    expect(find.textContaining('No access.'), findsOneWidget);
    expect(await savedFolder(tester), '/current');
    await tap(tester, 'OK');
    expect(find.byType(SettingsScreen), findsOneWidget);
  });
}
