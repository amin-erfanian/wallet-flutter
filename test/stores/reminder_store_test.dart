// The daily reminder cases of client/src/test/reminder-store.test.js
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/constants/reminder.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/reminder/reminder_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> containerWith(Map<String, dynamic> reminders, [Map<String, Object> prefs = const {}]) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    SharedPreferences.setMockInitialValues({
      'user': jsonEncode({'reminders': reminders}),
      ...prefs,
    });
    LocalStorage.resetForTesting();
    await LocalStorage.init();
    setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
    await dbPromise.putRecords('loans', [
      {'id': 'l1', 'totalPaymentsCount': 3, 'paidPayments': [1]},
    ]);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  Map<String, dynamic> setting(bool enabled, int hour, int minute) => {
        'enabled': enabled,
        'time': {'hour': hour, 'minute': minute},
      };
  List<Object?> summary(ProviderContainer c) => [
        for (final r in c.read(reminderProvider).reminders)
          [(r['target'] as Map)['type'], (r['target'] as Map)['id'], r['offsetDays'], r['time']],
      ];

  test('the old daily setting becomes one daily reminder, once', () async {
    final c = await containerWith({'daily': setting(true, 20, 13)});
    final store = c.read(reminderProvider.notifier);
    await store.migrateLegacyDailySetting();
    await store.migrateLegacyDailySetting();
    expect(summary(c), [
      ['daily', 'daily', 0, '20:10'],
    ]);
    expect(((c.read(userProvider).data['reminders'] as Map)['daily'] as Map)['enabled'], false);
  });

  test('off ones add nothing; an installment one that was moved before is not moved again', () async {
    var c = await containerWith({'daily': setting(false, 19, 0), 'installment': setting(false, 8, 0)});
    await c.read(reminderProvider.notifier).migrateLegacyDailySetting();
    await c.read(reminderProvider.notifier).migrateLegacyInstallmentSetting();
    expect(summary(c), isEmpty);

    c = await containerWith(
      {'installment': setting(true, 8, 0)},
      {'remindersMigratedFromInstallmentSetting': 'true'},
    );
    await c.read(reminderProvider.notifier).migrateLegacyInstallmentSetting();
    expect(summary(c), isEmpty);
  });

  test('deletes only the chosen reminder', () async {
    final c = await containerWith(const {});
    final store = c.read(reminderProvider.notifier);
    await store.setTargetReminders(DAILY_TARGET, [
      {'offsetDays': 0, 'time': '21:00'},
      {'offsetDays': 0, 'time': '14:00'},
    ]);
    final evening = c.read(reminderProvider).reminders.firstWhere((r) => r['time'] == '21:00');
    await store.deleteReminder(evening);
    expect(summary(c), [
      ['daily', 'daily', 0, '14:00'],
    ]);
  });
}
