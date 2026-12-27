// Phase 14 screens: local backup, sync, support, pull to refresh and the
// backup row of the exit sheet, at both phone sizes.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:poolato/components/common/base/base_toggle.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/plugins/local_backup_storage.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:poolato/sync_service/sync_service.dart';
import 'package:poolato/utilities/is_premium_user_utilities.dart';
import 'package:toastification/toastification.dart';

import '../support/app_harness.dart';

const _fixture = 'Backup.poolato.1405_05_29_14-30-05.json';

Directory _mockStorage(WidgetTester tester) {
  final documents = Directory.systemTemp.createTempSync('poolato_backup');
  addTearDown(() => documents.deleteSync(recursive: true));
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    LocalBackupStorage.channel,
    (call) async => switch (call.method) {
      'documentsPath' => {'path': documents.path},
      'ensureStoragePermission' => {'granted': true},
      'pickDirectory' => throw PlatformException(code: 'CANCELLED'),
      _ => null,
    },
  );
  return Directory('${documents.path}/Poolato/backups')..createSync(recursive: true);
}

/// Real files, the database and isolates finish on the real clock, what
/// awaits them on the tests' one: both move on in turns.
Future<void> _real(WidgetTester tester, Future<void> Function() action, {Finder? until}) async {
  await action();
  for (var i = 0; i < (until == null ? 40 : 400); i++) {
    if (until != null && until.evaluate().isNotEmpty) return;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 30));
  }
}

Future<void> _clearToasts(WidgetTester tester) async {
  toastification.dismissAll();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, GoRouter router, String path) async {
  await _real(tester, () async => router.go(path));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => premiumUserForTesting = null);

  for (final (name, size) in [('usual', usualPhone), ('small', smallPhone)]) {
    testWidgets('local backup: make, restore, delete ($name)', (tester) async {
      final folder = _mockStorage(tester);
      final container = await bootApp(tester, size);
      await _open(tester, routerOf(tester), '/tools/local');
      expect(find.text('Documents/Poolato/backups'), findsOneWidget);
      expect(find.text('هنوز هیچ نسخه پشتیبانی در این مسیر ذخیره نشده است.'), findsOneWidget);
      expect(find.text('۰ نسخه'), findsOneWidget);

      // a cancelled folder picker changes nothing
      await tapOn(tester, byKey('backup-change-directory'));
      expect(find.text('Documents/Poolato/backups'), findsOneWidget);

      await _real(tester, () => tester.tap(byKey('backup-create')));
      expect(find.text('فایل پشتیبان با موفقیت ایجاد شد.'), findsOneWidget);
      await _clearToasts(tester);
      expect(find.text('۱ نسخه'), findsOneWidget);
      final made = folder.listSync().single.uri.pathSegments.last;

      // tapping it restores: what was added since is gone
      await tester.runAsync(() => dbPromise.putRecord('resources', {'id': 'later', 'name': 'later', 'type': 'cash'}));
      await tapOn(tester, byKey('backup-$made'));
      expect(find.text('بازیابی اطلاعات پشتیبان؟'), findsOneWidget);
      await tapOn(tester, byKey('restore-backup-cancel'));
      expect(find.text('بازیابی اطلاعات پشتیبان؟'), findsNothing);

      await tapOn(tester, byKey('backup-$made'));
      await _real(tester, () => tester.tap(byKey('restore-backup-confirm')), until: find.text('اطلاعات با موفقیت بازیابی شد.'));
      expect(find.text('اطلاعات با موفقیت بازیابی شد.'), findsOneWidget);
      await _clearToasts(tester);
      expect(find.text('بازیابی اطلاعات پشتیبان؟'), findsNothing);
      final resources = await tester.runAsync(() => dbPromise.getAllRecords('resources'));
      expect([for (final r in resources!) r['id']], unorderedEquals(['a', 'b', 'c']));

      // a file that isn't one: the modal stays, the data too
      File('${folder.path}/Backup.poolato.bad.json').writeAsStringSync('oops');
      await _open(tester, routerOf(tester), '/tools/sync');
      await _open(tester, routerOf(tester), '/tools/local');
      await tapOn(tester, byKey('backup-Backup.poolato.bad.json'));
      await _real(tester, () => tester.tap(byKey('restore-backup-confirm')));
      expect(find.text('فایل انتخاب شده یک فایل پشتیبان معتبر نیست.'), findsOneWidget);
      await _clearToasts(tester);
      await tapOn(tester, byKey('restore-backup-cancel'));

      await tapOn(tester, byKey('backup-options-Backup.poolato.bad.json'));
      expect(find.text('اشتراک‌گذاری'), findsOneWidget);
      await tapOn(tester, find.text('حذف'));
      await _real(tester, () => tester.tap(find.text('حذف کن!')));
      expect(find.text('فایل پشتیبان حذف شد.'), findsOneWidget);
      await _clearToasts(tester);
      expect(byKey('backup-Backup.poolato.bad.json'), findsNothing);
      expect(folder.listSync(), hasLength(1));

      expect(tester.takeException(), null);
      await endApp(tester, container);
    });
  }

  testWidgets("an old Vue backup restores and its wallets' balances are derived", (tester) async {
    final folder = _mockStorage(tester);
    File('test/fixtures/$_fixture').copySync('${folder.path}/$_fixture');
    final container = await bootApp(tester, usualPhone);
    await _open(tester, routerOf(tester), '/tools/local');
    await tapOn(tester, byKey('backup-$_fixture'));
    await _real(tester, () => tester.tap(byKey('restore-backup-confirm')), until: find.text('اطلاعات با موفقیت بازیابی شد.'));
    await _clearToasts(tester);
    final wallet = container.read(resourceProvider).allResources.single;
    expect(wallet['name'], 'نقد');
    expect(wallet['currentBalance'], 1);
    expect(wallet['openingBalance'], isNotNull);
    await endApp(tester, container);
  });

  testWidgets('sync page', (tester) async {
    final container = await bootApp(tester, usualPhone);
    await _open(tester, routerOf(tester), '/tools/sync');
    expect(find.text('هرگز'), findsOneWidget);

    // the sub-switches follow the main one
    bool isOn(String key) => tester.widget<BaseToggle>(byKey(key)).checked;
    container.read(userProvider.notifier).setSyncActivation(true);
    container.read(userProvider.notifier).setPullToRefreshEnabled(true);
    await tester.pumpAndSettle();
    expect(isOn('pull-to-refresh-switch'), isTrue);
    await tapOn(tester, byKey('auto-sync-switch'));
    expect(isOn('auto-sync-switch'), isTrue);
    await tapOn(tester, byKey('sync-activation-switch'));
    expect([isOn('auto-sync-switch'), isOn('pull-to-refresh-switch')], [false, false]);
    await tapOn(tester, byKey('auto-sync-switch'));
    expect(isOn('auto-sync-switch'), isFalse);

    // logged out: to the login page
    await tapOn(tester, byKey('sync-now'));
    expect(find.text('ورود به حساب'), findsOneWidget);
    await tapOn(tester, find.text('بیخیالش..'));

    container.read(userProvider.notifier).patch({'isLoggedIn': true});
    SyncRegistry.group1.clear();
    SyncRegistry.group2.clear();
    SyncRegistry.group3.clear();
    premiumUserForTesting = true;
    await _real(tester, () => tester.tap(byKey('sync-now')));
    await tester.pumpAndSettle();
    expect(find.text('کمتر از یک دقیقه قبل'), findsOneWidget);
    expect(tester.takeException(), null);
    await endApp(tester, container);
  });

  testWidgets('support page checks the form', (tester) async {
    final container = await bootApp(tester, smallPhone);
    await _open(tester, routerOf(tester), '/tools/support');
    for (final way in ['telegram', 'bale', 'gmail']) {
      expect(byKey('support-$way'), findsOneWidget);
    }
    await tester.scrollUntilVisible(byKey('support-submit'), 200, scrollable: find.byType(Scrollable).first);
    await tapOn(tester, byKey('support-submit'));
    expect(find.text('ایمیل الزامی است'), findsOneWidget);
    expect(find.text('متن پیام الزامی است'), findsOneWidget);
    await tester.enterText(find.descendant(of: byKey('support-email'), matching: find.byType(TextField)), 'a@b');
    await tester.enterText(byKey('support-message'), 'سلام');
    await tester.pumpAndSettle();
    expect(find.text('ایمیل باید یک پست الکترونیک معتبر باشد'), findsOneWidget);
    expect(find.text('متن پیام الزامی است'), findsNothing);
    await tester.enterText(find.descendant(of: byKey('support-email'), matching: find.byType(TextField)), 'a@b.co');
    await tester.pumpAndSettle();
    expect(find.text('ایمیل باید یک پست الکترونیک معتبر باشد'), findsNothing);
    expect(tester.takeException(), null);
    await endApp(tester, container);
  });

  testWidgets('pulling the page down syncs', (tester) async {
    final container = await bootApp(tester, usualPhone);
    var syncs = 0;
    SyncRegistry.group1
      ..clear()
      ..['count'] = () async => syncs++;
    SyncRegistry.group2.clear();
    SyncRegistry.group3.clear();
    Future<void> pull(double from, double by) async {
      await _real(tester, () => tester.dragFrom(Offset(200, from), Offset(0, by)));
      await tester.pumpAndSettle();
    }

    await pull(60, 150);
    expect(find.text('ورود به حساب'), findsOneWidget);
    await tapOn(tester, find.text('بیخیالش..'));

    container.read(userProvider.notifier).patch({'isLoggedIn': true});
    premiumUserForTesting = true;
    await pull(60, 80); // not far enough
    await pull(300, 200); // not from the top
    expect(syncs, 0);
    // the app logged the made-up user out meanwhile
    container.read(userProvider.notifier).patch({'isLoggedIn': true});
    await pull(60, 150);
    expect(syncs, 1);
    expect(localStorage.getItem('lastSyncDate'), isNotNull);

    container.read(userProvider.notifier).setPullToRefreshEnabled(false);
    await tester.pumpAndSettle();
    await pull(60, 150);
    expect(syncs, 1);
    await endApp(tester, container);
  });

  testWidgets('the exit sheet makes a backup', (tester) async {
    final folder = _mockStorage(tester);
    final container = await bootApp(tester, smallPhone);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('آخرین پشتیبان: هرگز'), findsOneWidget);
    await _real(tester, () => tester.tap(find.text('پشتیبان محلی')));
    await tester.pumpAndSettle();
    expect(find.text('آخرین پشتیبان: کمتر از یک دقیقه قبل'), findsOneWidget);
    expect(folder.listSync(), hasLength(1));
    await endApp(tester, container);
  });
}
