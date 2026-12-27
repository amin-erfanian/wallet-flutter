// Backup files: the Vue app's ones restore here, ours keep its format.
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/libs/cipher.dart';
import 'package:poolato/modules/local_backup/backup_data.dart';
import 'package:poolato/modules/local_backup/local_backup.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/plugins/local_backup_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory documents;
  late Map<String, Object? Function(Map<Object?, Object?> arguments)> native;

  setUp(() async {
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (call) async => null);
    documents = Directory.systemTemp.createTempSync('poolato_backup');
    native = {
      'documentsPath': (_) => {'path': documents.path},
      'ensureStoragePermission': (_) => {'granted': true},
    };
    messenger.setMockMethodCallHandler(
        LocalBackupStorage.channel, (call) async => native[call.method]!(call.arguments as Map? ?? const {}));
    SharedPreferences.setMockInitialValues({});
    LocalStorage.resetForTesting();
    await LocalStorage.init();
    setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  });
  tearDown(() async {
    await dbPromise.close();
    documents.deleteSync(recursive: true);
  });

  test('restores a file the Vue app made, replacing everything', () async {
    await dbPromise.putRecord('goals', {'id': 'old', 'title': 'x'});
    await dbPromise.putRecord('transactions', {'id': 'old'});
    await restoreBackup(File('test/fixtures/Backup.poolato.1405_05_29_14-30-05.json').readAsStringSync());

    final transactions = {for (final t in await dbPromise.getAllRecords('transactions')) t['id']: t};
    expect(transactions.keys, {'t1', 't2'});
    expect(transactions['t1'], {
      'id': 't1',
      'type': 'expense',
      'amount': 12500,
      'category': '680298af63628334c8873d3b',
      'resource': 'w1',
      'resourceType': 'resource',
      'date': '1405/05/29',
      'createdAt': '1970-01-01T00:00:00.000Z',
      'description': 'خرید نان',
      'lastModified': 1755000000000,
      'isDeleted': false,
      'unknownField': {
        'a': [1, null],
      },
    });
    expect(transactions['t2']!['amount'], '700');
    expect((await dbPromise.getAllRecords('resources')).single['name'], 'نقد');
    expect(await dbPromise.countRecords('categories'), 1);
    // a store the old version didn't have
    expect(await dbPromise.countRecords('goals'), 0);
  });

  test('our own file has every store and restores the same data', () async {
    await dbPromise.putRecord('transactions', {'id': 't', 'amount': 5.5, 'tags': [], 'x': null});
    await dbPromise.putRecord('reminders', {
      'id': 'r',
      'target': {'type': 'loan', 'id': 'l'},
    });
    final before = {for (final s in tableSpecs) s.storeName: await dbPromise.getAllRecords(s.storeName)};

    final envelope = jsonDecode(await serializeBackup()) as Map;
    expect(envelope['type'], 'poolato-local-backup');
    expect(envelope['formatVersion'], 1);
    expect(envelope['dbVersion'], 16);
    expect(envelope['createdAt'], isA<int>());

    await dbPromise.deleteAllData();
    await restoreBackup(jsonEncode(envelope));
    expect({for (final s in tableSpecs) s.storeName: await dbPromise.getAllRecords(s.storeName)}, before);
  });

  test('a bad file says so and leaves the data', () async {
    await dbPromise.putRecord('transactions', {'id': 'mine'});
    String file(Object? payload) => jsonEncode({'type': 'poolato-local-backup', 'payload': payload});
    final wrongKey = Cipher('other').encrypt({'transactions': []});
    for (final (content, message) in [
      ('not json', 'فایل انتخاب شده یک فایل پشتیبان معتبر نیست.'),
      ('[]', 'فایل انتخاب شده یک فایل پشتیبان معتبر نیست.'),
      ('{"type":"other","payload":"x"}', 'فایل انتخاب شده یک فایل پشتیبان معتبر نیست.'),
      (file(5), 'فایل انتخاب شده یک فایل پشتیبان معتبر نیست.'),
      (file('abc'), 'رمزگشایی فایل پشتیبان با خطا مواجه شد.'),
      (file(wrongKey), 'رمزگشایی فایل پشتیبان با خطا مواجه شد.'),
      (file(cipher.encrypt(null)), 'اطلاعات فایل پشتیبان معتبر نیست.'),
    ]) {
      await expectLater(
          restoreBackup(content), throwsA(isA<BackupError>().having((e) => e.message, 'message', message)));
    }
    // a record without its key fails half way: rolled back
    await expectLater(
      restoreBackup(file(cipher.encrypt({
        'transactions': [
          {'id': 'new'},
          {'amount': 1},
        ],
      }))),
      throwsArgumentError,
    );
    expect((await dbPromise.getAllRecords('transactions')).single['id'], 'mine');
  });

  test('file name', () {
    expect(generateBackupFileName(DateTime(2026, 8, 20, 14, 3, 5)), 'Backup.poolato.1405_05_29_14-03-05.json');
  });

  test('the Documents folder: made, listed newest first, read, deleted', () async {
    final storage = await getBackupStorage();
    expect(storage.path, 'Documents/Poolato/backups');
    expect(await storage.list(), isEmpty);
    expect(getLastBackupDate(), null);

    await createBackup(storage);
    expect(getLastBackupDate(), closeTo(DateTime.now().millisecondsSinceEpoch, 5000));
    final folder = '${documents.path}/Poolato/backups';
    File('$folder/Backup.poolato.old.json')
      ..writeAsStringSync('old')
      ..setLastModifiedSync(DateTime(2020));
    File('$folder/other.json').writeAsStringSync('{}');

    final entries = await storage.list();
    expect(entries, hasLength(2));
    expect(entries.last.name, 'Backup.poolato.old.json');
    expect(entries.last.size, 3);
    expect(entries.last.modifiedAt, DateTime(2020).millisecondsSinceEpoch);
    expect(await storage.read(entries.last), 'old');
    await deleteBackup(storage, entries.last);
    expect(await storage.list(), hasLength(1));
  });

  test('no storage permission', () async {
    native['ensureStoragePermission'] = (_) => {'granted': false};
    await expectLater((await getBackupStorage()).list(), throwsA(isA<BackupError>()));
  });

  test('a picked folder: remembered, until its permission is gone', () async {
    native['pickDirectory'] = (_) => throw PlatformException(code: 'CANCELLED');
    expect(await changeBackupDirectory(), null);

    native['pickDirectory'] = (_) => {'uri': 'content://tree', 'path': 'storage/My'};
    expect((await changeBackupDirectory())!.path, 'storage/My');

    var granted = true;
    final written = <Object?>[];
    native['hasDirectoryAccess'] = (a) => {'granted': granted && a['uri'] == 'content://tree'};
    native['writeFile'] = (a) {
      written.add(a['name']);
      return {'uri': 'x'};
    };
    native['listFiles'] = (a) => {
          'files': [
            {'uri': 'u1', 'name': 'Backup.poolato.1.json', 'size': 1, 'modifiedAt': 1},
            {'uri': 'u2', 'name': 'Backup.poolato.2.json', 'size': 2, 'modifiedAt': 2},
            {'uri': 'u3', 'name': 'photo.jpg', 'size': 3, 'modifiedAt': 3},
          ],
        };
    final storage = await getBackupStorage();
    expect(storage.path, 'storage/My');
    await storage.save('n', 'c');
    expect(written, ['n']);
    expect([for (final e in await storage.list()) e.id], ['u2', 'u1']);

    granted = false;
    expect((await getBackupStorage()).path, 'Documents/Poolato/backups');
    granted = true;
    expect((await getBackupStorage()).path, 'Documents/Poolato/backups');
  });
}
