// The notes' and checks' stores, and the due page's grouping over them.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/constants/check.dart';
import 'package:poolato/index_db/checks.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/check/check_notifier.dart';
import 'package:poolato/stores/note/note_notifier.dart';
import 'package:poolato/stores/reminder/reminder_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/views/due/due_composable.dart';
import 'package:poolato/views/tools/check/check.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

Future<ProviderContainer> _setup(WidgetTester tester) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues({});
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  await tester.pumpWidget(const ToastificationWrapper(child: MaterialApp(home: SizedBox())));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

Rec _note(String text, String due, {String priority = 'none'}) =>
    {'text': text, 'due': due, 'status': 'todo', 'priority': priority};

Rec _check(String idNumber, String due, {Object amount = '1500', String type = 'income'}) => {
      'type': type,
      'amount': amount,
      'bank': {'key': 'melli', 'icon': 'melli', 'nameFA': 'ملی'},
      'status': 'in_progress',
      'idNumber': idNumber,
      'due': due,
      'contacts': [
        {'id': 'c1', 'name': 'علی'},
      ],
      'description': '',
      'currency': 'تومان',
    };

void main() {
  testWidgets('notes: created, ordered, toggled, deleted; the third is premium', (tester) async {
    final container = await _setup(tester);
    final store = container.read(noteProvider.notifier);
    List<Object?> order() => [for (final n in container.read(noteProvider).orderedNotes) n['text']];

    late Rec first;
    await tester.runAsync(() async {
      first = await store.createNote(_note('a', '1405/5/10'));
      await store.createNote(_note('b', '1405/5/9', priority: 'high'));
    });
    expect(first['id'], isNotEmpty);
    expect(container.read(noteProvider).notes.map((n) => n['index']).toSet(), hasLength(2));

    store.setSortMode('date');
    expect(order(), ['b', 'a']);
    store.setSortMode('custom');
    final custom = order();
    await tester.runAsync(() async {
      final notes = container.read(noteProvider).orderedNotes;
      await store.editNote({...notes[0], 'index': 1});
      await store.editNote({...notes[1], 'index': 0});
    });
    expect(order(), custom.reversed);
    expect(localStorage.getItem('note-sort-mode'), 'custom');

    Object? error;
    await tester.runAsync(() async {
      try {
        await store.createNote(_note('c', '1405/5/1'));
      } catch (e) {
        error = e;
      }
    });
    expect(error, isA<PremiumPurchaseError>());

    await tester.runAsync(() async {
      Rec current() => container.read(noteProvider).notes.firstWhere((n) => n['id'] == first['id']);
      await store.toggleNoteStatus(current());
      expect(current()['status'], 'done');
      await container.read(reminderProvider.notifier).setTargetReminders({'type': 'note', 'id': first['id']}, [
        {'offsetDays': 1, 'time': '09:00'},
      ]);
      expect(container.read(reminderProvider).remindersOf('note', first['id']), hasLength(1));
      await store.deleteNote(current());
    });
    expect(order(), ['b']);
    expect(container.read(reminderProvider).remindersOf('note', first['id']), isEmpty);
    await _drainToasts(tester);
  });

  testWidgets('checks: stored by keys, listed with records', (tester) async {
    final container = await _setup(tester);
    final store = container.read(checkProvider.notifier);
    late Rec created;
    Rec? stored;
    await tester.runAsync(() async {
      await dbPromise.putRecords('contacts', [
        {'id': 'c1', 'name': 'علی', 'lastModified': 1},
      ]);
      created = await store.createCheck(_check('123', '1405/5/10', amount: '1,500'));
      stored = await idbGetCheckById(created['id']);
    });
    expect(stored?['bank'], 'melli');
    expect(stored?['contacts'], ['c1']);
    expect(stored?['amount'], 1500);
    final listed = container.read(checkProvider).checkById(created['id'])!;
    expect((listed['bank'] as Map)['key'], 'melli');
    expect(((listed['contacts'] as List).single as Map)['name'], 'علی');

    await tester.runAsync(() => store.deleteCheck(listed));
    expect(container.read(checkProvider).orderedChecks, isEmpty);
    await tester.runAsync(() async => stored = await idbGetCheckById(created['id']));
    expect(stored?['isDeleted'], isTrue);
    await _drainToasts(tester);
  });

  testWidgets('a check leaving collected deletes its transaction', (tester) async {
    final container = await _setup(tester);
    final checks = container.read(checkProvider.notifier);
    late Object? checkId;
    num? balance() => container.read(resourceProvider).resourceList.single['currentBalance'] as num?;
    Rec check() => container.read(checkProvider).checkById(checkId)!;

    await tester.runAsync(() async {
      await dbPromise.putRecords('resources', [
        {
          'id': 'a',
          'name': 'wa',
          'currentBalance': 1000,
          'openingBalance': 1000,
          'currency': 'تومان',
          'type': 'cash',
          'icon': 'wallet',
          'color': 'blue',
          'index': 0,
          'lastModified': 1,
        },
      ]);
      await dbPromise.putRecords('categories', [
        {'id': 'cat1', 'name': 'خرید', 'type': 'income', 'icon': 'cart', 'lastModified': 1},
      ]);
      await container.read(resourceProvider.notifier).getResourceList();
      checkId = (await checks.createCheck(_check('123', '1405/5/10')))['id'];
      await checks.editCheck({...check(), 'status': 'collected'});
      final saved = await container.read(transactionProvider.notifier).addTransaction({
        'type': 'income',
        'amount': '1500',
        'category': {'id': 'cat1'},
        'resource': {'id': 'a'},
        'currency': 'تومان',
        'date': getCurrentJalaaliDateTime(),
        'hasCommission': false,
        'commissionAmount': '',
      });
      await checks.linkCheckTransaction(checkId, '${saved?['id']}');
    });
    expect(check()['statusChangedAt'], getCurrentJalaaliDateTime());
    expect(check()['transactionId'], isNotEmpty);
    expect(balance(), 2500);

    // collected -> deposited keeps it
    await tester.runAsync(() => checks.editCheck({...check(), 'status': 'deposited'}));
    expect(balance(), 2500);
    await tester.runAsync(() => checks.editCheck({...check(), 'status': 'bounced'}));
    expect(check()['transactionId'], isNull);
    expect(balance(), 1000);
    expect(container.read(transactionProvider).transactionList, isEmpty);
    await _drainToasts(tester);
  });

  test('the checks page: filters, and a drag of only the shown checks', () {
    final check = _check('1', '1405/5/10');
    expect(matchesSheetFilters(const CheckFilters(), check), isTrue);
    expect(matchesSheetFilters(const CheckFilters(), {...check, 'isArchived': true}), isFalse);
    expect(matchesSheetFilters(const CheckFilters(showArchived: true), {...check, 'isArchived': true}), isTrue);
    expect(matchesSheetFilters(const CheckFilters(statuses: ['bounced']), check), isFalse);
    expect(matchesSheetFilters(const CheckFilters(banks: [{'key': 'melli'}]), check), isTrue);
    expect(matchesSheetFilters(const CheckFilters(contacts: [{'id': 'c2'}]), check), isFalse);

    final all = [for (final id in ['a', 'x', 'b', 'c']) <String, dynamic>{'id': id}];
    final dragged = [all[3], all[0], all[2]];
    expect(mergeDraggedOrder(all, dragged).map((c) => c['id']), ['c', 'x', 'a', 'b']);
    expect(CHECK_STATUSES.every(CHECK_STATUS_HINTS.containsKey), isTrue);
  });

  testWidgets('due: grouped by day in date order, and searched', (tester) async {
    final container = await _setup(tester);
    await tester.runAsync(() async {
      await container.read(noteProvider.notifier).createNote(_note('بیمه ماشین', '1405/10/2'));
      await container.read(noteProvider.notifier).createNote(_note('نان', '1405/9/30'));
      await container.read(checkProvider.notifier).createCheck(_check('4455', '1405/10/2'));
    });
    final groups = container.read(dueGroupsProvider);
    expect(groups.map((g) => g.date), ['1405/9/30', '1405/10/2']);
    expect(groups.last.notes, hasLength(1));
    expect(groups.last.checks, hasLength(1));

    // Persian digits and the Arabic ي match
    expect(searchDueGroups(groups, '۴۴').single.notes, isEmpty);
    expect(searchDueGroups(groups, 'بيمه').single.checks, isEmpty);
    expect(searchDueGroups(groups, 'در جریان').single.checks, hasLength(1));
    expect(searchDueGroups(groups, 'نیست'), isEmpty);
    await _drainToasts(tester);
  });
}
