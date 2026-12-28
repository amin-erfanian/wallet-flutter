import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/legacy_import/legacy_import.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/views/legacy_import_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late PoolatoDatabase database;
  final secure = <String, String>{};

  setUp(() async {
    secure.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = call.arguments as Map;
        if (call.method == 'write') secure['${args['key']}'] = '${args['value']}';
        return null;
      },
    );
    SharedPreferences.setMockInitialValues({});
    LocalStorage.resetForTesting();
    await LocalStorage.init();
    dir = await Directory.systemTemp.createTemp('legacy_import_test');
    database = PoolatoDatabase(NativeDatabase.memory());
  });
  tearDown(() async {
    await database.close();
    await dir.delete(recursive: true);
  });

  final transaction = {
    'id': 't1',
    'type': 'expense',
    'amount': '12500', // old data may hold a string
    'category': 'food',
    'resource': 'a',
    'date': '1405/1/2',
    'description': 'نان "سنگک"\nو پنیر',
    'aFieldThisVersionDoesNotKnow': {'x': 1},
  };

  Future<File> export({int transactionCount = 1, bool withEnd = true}) async {
    final lines = [
      {
        'type': 'localStorage',
        'data': {'theme': 'dark', 'token': 'secret', 'user': '{"hasSeenIntro":true}'},
      },
      {
        'type': 'stores',
        'stores': ['transactions', 'categories', 'someday'],
      },
      {
        'type': 'records',
        'store': 'transactions',
        'records': [transaction],
      },
      {
        'type': 'records',
        'store': 'categories',
        'records': [
          {'id': 'food', 'name': 'خوراک', 'type': 'expense', 'icon': 'cart', 'color': 'blue'},
        ],
      },
      {
        'type': 'records',
        'store': 'someday',
        'records': [
          {'id': 1},
        ],
      },
      if (withEnd)
        {
          'type': 'done',
          'counts': {'transactions': transactionCount, 'categories': 1, 'someday': 1},
        },
    ];
    final file = File('${dir.path}/export.ndjson');
    await file.writeAsString('${lines.map(jsonEncode).join('\n')}\n');
    return file;
  }

  test('everything moves as it was: records, preferences, the token to the secure storage', () async {
    await importLegacyExport(await export(), database: database, storage: LocalStorage.instance);
    expect(await database.getAllRecords('transactions'), [transaction]);

    final categories = await database.getAllRecords('categories');
    // the old ones replace the defaults of the new database, plus the ones the app needs
    expect(categories.map((c) => c['id']), contains('food'));
    expect(categories, hasLength(1 + permanentCategories.length));

    expect(localStorage.getItem('theme'), 'dark');
    expect(localStorage.getItem('user'), '{"hasSeenIntro":true}');
    expect(localStorage.getItem('token'), 'secret');
    expect(secure, {'token': 'secret'});
    expect((await SharedPreferences.getInstance()).getString('token'), isNull);
  });

  test('an incomplete file changes nothing, and trying again works', () async {
    final before = await database.getAllRecords('categories');
    for (final bad in [() => export(withEnd: false), () => export(transactionCount: 2)]) {
      await expectLater(
        importLegacyExport(await bad(), database: database, storage: LocalStorage.instance),
        throwsA(isA<LegacyImportException>()),
      );
      expect(await database.getAllRecords('transactions'), isEmpty);
      expect(await database.getAllRecords('categories'), before);
      expect(localStorage.getItem('theme'), isNull);
    }
    await importLegacyExport(await export(), database: database, storage: LocalStorage.instance);
    await importLegacyExport(await export(), database: database, storage: LocalStorage.instance);
    expect(await database.getAllRecords('transactions'), hasLength(1));
  });

  testWidgets('the page: a failure can be retried, or skipped after asking', (tester) async {
    var fails = true;
    var imports = 0;
    var skips = 0;
    var done = 0;
    Future<void> open() async {
      await tester.pumpWidget(LegacyImportApp(
        key: UniqueKey(),
        onImport: () async {
          imports++;
          if (fails) throw const LegacyImportException('export', 'timeout');
        },
        onSkip: () async => skips++,
        onDone: () => done++,
      ));
      await tester.pump();
      await tester.pump();
    }

    await open();
    expect(find.text('انتقال اطلاعات انجام نشد'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('legacy-import-skip')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('legacy-import-back')));
    await tester.pump();
    expect([skips, done], [0, 0]);
    fails = false;
    await tester.tap(find.byKey(const ValueKey('legacy-import-retry')));
    await tester.pump();
    expect([imports, done], [2, 1]);

    fails = true;
    await open();
    await tester.tap(find.byKey(const ValueKey('legacy-import-skip')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('legacy-import-skip-confirm')));
    await tester.pump();
    expect([skips, done], [1, 2]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1)); // the error report's request
  });
}
