// Phase 11 in the real app: the notes, checks and due pages, their sheets and
// the two dashboard widgets open without a layout or lifecycle error on a
// usual and on a small phone, and their main flows work.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/stores/check/check_notifier.dart';
import 'package:poolato/stores/contacts/contacts_notifier.dart';
import 'package:poolato/stores/note/note_notifier.dart';
import 'package:poolato/stores/reminder/reminder_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';

import '../support/app_harness.dart';

const _long = 'یک متن خیلی طولانی که در یک خط جا نمی‌شود و باید در دو خط یا با سه نقطه نشان داده شود تا چیزی بیرون نزند';

/// Straight into the database: the free plan adds only two of each.
Future<ProviderContainer> _bootSeeded(WidgetTester tester, Size size) async {
  final container = await bootApp(tester, size);
  await tester.runAsync(() async {
    final contacts = [for (final c in container.read(contactsProvider).contacts) c['id']];
    await dbPromise.putRecords('notes', [
      for (final (i, (text, days, status, priority)) in [
        ('نان بخر', 0, 'todo', 'none'),
        (_long, -4, 'todo', 'high'),
        ('بیمه', 6, 'todo', 'low'),
        ('تمام شده', -2, 'done', 'medium'),
      ].indexed)
        {
          'id': 'n$i',
          'text': text,
          'due': daysFromNow(days),
          'status': status,
          'priority': priority,
          'index': i,
          'lastModified': 1,
          'isDeleted': false,
        },
    ]);
    await dbPromise.putRecords('checks', [
      for (final (i, (type, amount, days, status, people, description)) in [
        ('expense', 123456789012, -6, 'in_progress', contacts, _long),
        ('income', 5000, 0, 'deposited', [contacts.first], ''),
        ('income', 900, 45, 'bounced', <Object?>[], 'بابت اجاره'),
      ].indexed)
        {
          'id': 'k$i',
          'type': type,
          'amount': amount,
          'currency': 'تومان',
          'bank': ['melli', 'mellat', 'saman'][i],
          'status': status,
          'statusChangedAt': daysFromNow(-1),
          'transactionId': null,
          'idNumber': '100$i',
          'due': daysFromNow(days),
          'contacts': people,
          'tags': <Object?>[],
          'description': description,
          'index': i,
          'lastModified': 1,
          'isDeleted': false,
          'isArchived': false,
        },
    ]);
    await container.read(noteProvider.notifier).loadNotes();
    await container.read(checkProvider.notifier).loadChecks();
    await container.read(reminderProvider.notifier).setTargetReminders({'type': 'note', 'id': 'n0'}, [
      {'offsetDays': 1, 'time': '09:00'},
    ]);
  });
  await tester.pumpAndSettle();
  return container;
}

Future<void> _go(WidgetTester tester, String path) async {
  routerOf(tester).go(path);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: path);
}

Future<void> _closeSheet(WidgetTester tester, Finder inside) async {
  Navigator.of(tester.element(inside.first)).pop();
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

/// A menu's sort mode, with the slide to the new order.
Future<void> _sortBy(WidgetTester tester, String mode) async {
  await tapOn(tester, byKey('options-trigger'));
  await tapOn(tester, byKey('option-sort'));
  await tapOn(tester, byKey('option-$mode'));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: mode);
}

double _top(WidgetTester tester, String key) => tester.getTopLeft(byKey(key)).dy;

void main() {
  for (final (name, size) in [('usual', usualPhone), ('small', smallPhone)]) {
    testWidgets('every page of phase 11 opens and scrolls ($name phone)', (tester) async {
      final container = await _bootSeeded(tester, size);
      await _go(tester, '/');
      expect(byKey('dashboard-note-n0'), findsOneWidget);
      await scrollThrough(tester);
      expect(tester.takeException(), isNull, reason: 'dashboard scrolled');

      for (final path in ['/tools/notes', '/tools/check', '/tools/check/k0', '/tools/check/k1', '/tools/check/none', '/due']) {
        await _go(tester, path);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull, reason: '$path scrolled');
      }
      await endApp(tester, container);
    });

    testWidgets('the sheets of phase 11 open ($name phone)', (tester) async {
      final container = await _bootSeeded(tester, size);

      Future<void> sheet(String path, String opener, String shows) async {
        await _go(tester, path);
        await tapOn(tester, byKey(opener));
        expect(tester.takeException(), isNull, reason: '$path $opener');
        expect(byKey(shows), findsWidgets, reason: '$path $opener');
        await scrollThrough(tester, sheet: true);
        expect(tester.takeException(), isNull, reason: '$path $opener scrolled');
        await _closeSheet(tester, byKey(shows));
      }

      await sheet('/tools/notes', 'notes-header-add', 'note-submit');
      await sheet('/tools/notes', 'note-n1', 'note-delete');
      await sheet('/tools/check', 'checks-header-add', 'check-submit');
      await sheet('/tools/check', 'checks-header-filter', 'check-filters-apply');
      await sheet('/tools/check/k0', 'check-detail-status', 'check-status-collected');
      await sheet('/tools/check/k0', 'check-detail-menu', 'check-menu-edit');
      await sheet('/due', 'due-check-status-k1', 'check-status-collected');
      await sheet('/due', 'due-note-n0', 'note-delete');

      // the keyboard over the note form
      await _go(tester, '/tools/notes');
      await tapOn(tester, byKey('note-n1'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'keyboard');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _closeSheet(tester, byKey('note-submit'));
      await endApp(tester, container);
    });
  }

  testWidgets('notes: the tabs, the orders, ticking one and dragging', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    await _go(tester, '/tools/notes');
    expect(byKey('note-n3'), findsNothing);
    // the past one first
    expect(_top(tester, 'note-n1'), lessThan(_top(tester, 'note-n0')));

    await _sortBy(tester, 'priority');
    expect(_top(tester, 'note-n1'), lessThan(_top(tester, 'note-n2')));
    await _sortBy(tester, 'custom');
    expect(_top(tester, 'note-n0'), lessThan(_top(tester, 'note-n1')));

    // dragged under the second one by its handle
    final handle = find.descendant(of: byKey('note-n0'), matching: find.byType(ReorderableDragStartListener));
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() async {
      await gesture.up();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_top(tester, 'note-n1'), lessThan(_top(tester, 'note-n0')));
    Rec note(String id) => container.read(noteProvider).notes.firstWhere((n) => n['id'] == id);
    expect(note('n1')['index'], lessThan(note('n0')['index'] as num));

    // ticked: it leaves for the done tab
    await tester.tap(byKey('note-check-n0'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.runAsync(() async {
      await tester.pump(const Duration(milliseconds: 400));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(note('n0')['status'], 'done');
    expect(byKey('note-n0'), findsNothing);
    await tapOn(tester, find.textContaining('(2)').last);
    expect(byKey('note-n0'), findsOneWidget);
    expect(byKey('note-n3'), findsOneWidget);
    await endApp(tester, container);
  });

  testWidgets('notes: one is edited, one deleted, through the form', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    await _go(tester, '/tools/notes');
    await tapOn(tester, byKey('note-n0'));
    await tester.enterText(find.descendant(of: byKey('note-text'), matching: find.byType(EditableText)), 'شیر بخر');
    await tapOn(tester, byKey('note-date-next'));
    await tapOn(tester, byKey('note-priority'));
    await tapOn(tester, byKey('note-priority-high'));
    await saveWith(tester, byKey('note-submit'));
    expect(tester.takeException(), isNull);
    expect(byKey('note-submit'), findsNothing);
    final saved = container.read(noteProvider).notes.firstWhere((n) => n['id'] == 'n0');
    expect((saved['text'], saved['due'], saved['priority']), ('شیر بخر', daysFromNow(1), 'high'));
    expect(container.read(reminderProvider).remindersOf('note', 'n0'), hasLength(1));

    await tapOn(tester, byKey('note-n1'));
    await saveWith(tester, byKey('note-delete'));
    expect(byKey('note-n1'), findsNothing);
    expect(byKey('note-submit'), findsNothing);
    await endApp(tester, container);
  });

  testWidgets('checks: the orders, a filter and its chip', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    await _go(tester, '/tools/check');
    expect(byKey('checks-group-past'), findsOneWidget);
    for (final mode in ['farthest', 'highest-amount', 'lowest-amount', 'created', 'manual']) {
      await _sortBy(tester, mode);
    }

    await tapOn(tester, byKey('checks-header-filter'));
    await tapOn(tester, byKey('check-filters-statuses'));
    await tapOn(tester, byKey('status-option-bounced'));
    await tapOn(tester, byKey('statuses-confirm'));
    await tapOn(tester, byKey('check-filters-apply'));
    expect(tester.takeException(), isNull);
    expect(byKey('check-k2'), findsOneWidget);
    expect(byKey('check-k0'), findsNothing);
    await tapOn(tester, byKey('checks-chip-remove-status-bounced'));
    expect(byKey('check-k0'), findsOneWidget);
    expect(container.read(checkProvider).filters.isActive, isFalse);
    await endApp(tester, container);
  });

  testWidgets('checks: one is edited, its status changed, then deleted', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    Rec? check() => container.read(checkProvider).checkById('k0');
    await _go(tester, '/tools/check');
    await tapOn(tester, byKey('check-k0'));
    expect(byKey('check-detail-amount'), findsOneWidget);

    await tapOn(tester, byKey('check-detail-menu'));
    await tapOn(tester, byKey('check-menu-edit'));
    final amount = find.descendant(of: byKey('check-amount'), matching: find.byType(EditableText));
    await tester.enterText(amount, '۲۵۰۰');
    expect(tester.widget<EditableText>(amount).controller.text, '2,500');
    await tester.enterText(amount, '0');
    expect(tester.widget<EditableText>(amount).controller.text, '2,500');
    await saveWith(tester, byKey('check-submit'));
    expect(tester.takeException(), isNull);
    expect(check()?['amount'], 2500);
    expect((check()?['bank'] as Map)['key'], 'melli');

    // collected: asks for its transaction
    expect(byKey('check-ask'), findsNothing);
    await tapOn(tester, byKey('check-detail-status'));
    await saveWith(tester, byKey('check-status-collected'));
    expect(check()?['status'], 'collected');
    expect(byKey('check-ask'), findsOneWidget);
    await tapOn(tester, byKey('check-add-transaction'));
    expect(tester.takeException(), isNull, reason: 'add transaction');
    Navigator.of(tester.element(find.byType(EditableText).last)).pop();
    await tester.pumpAndSettle();

    await tapOn(tester, byKey('check-detail-menu'));
    await tapOn(tester, byKey('check-menu-delete'));
    await saveWith(tester, find.text('حذف کن!'));
    expect(tester.takeException(), isNull);
    expect(check(), isNull);
    expect(byKey('checks-add-card'), findsOneWidget, reason: 'back on the list');
    await endApp(tester, container);
  });

  testWidgets('checks: editing keeps the currency, whatever the main one is', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    Rec check() => container.read(checkProvider).checkById('k1')!;
    final amount = find.descendant(of: byKey('check-amount'), matching: find.byType(EditableText));
    Future<void> edit(String shown, {String? typed}) async {
      await _go(tester, '/tools/check/k1');
      await tapOn(tester, byKey('check-detail-menu'));
      await tapOn(tester, byKey('check-menu-edit'));
      expect(tester.widget<EditableText>(amount).controller.text, shown);
      if (typed != null) await tester.enterText(amount, typed);
      await saveWith(tester, byKey('check-submit'));
      expect(tester.takeException(), isNull);
    }

    void main(String name) => container.read(userProvider.notifier).setCurrency({'name': name});

    main('ریال');
    await tester.pumpAndSettle();
    await edit('50,000');
    expect((check()['amount'], check()['currency']), (5000, 'تومان'));
    await edit('50,000', typed: '70000');
    expect((check()['amount'], check()['currency']), (7000, 'تومان'));

    main('دلار');
    await tester.pumpAndSettle();
    await edit('7,000');
    expect((check()['amount'], check()['currency']), (7000, 'تومان'));
    await endApp(tester, container);
  });

  testWidgets('due: the calendar, past days and the search', (tester) async {
    final container = await _bootSeeded(tester, smallPhone);
    await _go(tester, '/due');
    expect(byKey('due-group-${daysFromNow(0)}'), findsOneWidget);
    expect(byKey('due-group-${daysFromNow(-2)}'), findsNothing);

    // two days back shows that day's note too
    await tapOn(tester, byKey('due-day-prev'));
    await tapOn(tester, byKey('due-day-prev'));
    expect(byKey('due-note-n3'), findsOneWidget);
    expect(byKey('due-note-n1'), findsNothing);

    // opens and closes without an overflow
    final calendar = find.byWidgetPredicate((w) => w.key == const ValueKey('due-calendar'));
    final heading = tester.getTopLeft(calendar) + const Offset(300, 28);
    await tester.tapAt(heading);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'open');
    await tester.tapAt(heading);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'closed');

    await tapOn(tester, byKey('search-toggle'));
    await tester.enterText(find.descendant(of: byKey('search-input'), matching: find.byType(EditableText)), '1001');
    await tester.pumpAndSettle();
    expect(byKey('due-check-k1'), findsOneWidget);
    expect(byKey('due-note-n0'), findsNothing);
    await tester.enterText(find.descendant(of: byKey('search-input'), matching: find.byType(EditableText)), 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('رویدادی با این جستجو پیدا نشد!'), findsOneWidget);
    await tester.enterText(find.descendant(of: byKey('search-input'), matching: find.byType(EditableText)), '');
    await tester.pumpAndSettle();

    // a tile opens its page, a check its own
    await tapOn(tester, byKey('due-event-notes'));
    expect(byKey('notes-add-card'), findsOneWidget);
    await _go(tester, '/due');
    await tapOn(tester, byKey('due-check-k1'));
    expect(byKey('check-detail-amount'), findsOneWidget);
    await endApp(tester, container);
  });
}
