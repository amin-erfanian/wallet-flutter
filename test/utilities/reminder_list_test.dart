// The upstream src/test/reminder-list.test.js, on the Dart port.
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/utilities/reminder_list_utilities.dart';
import 'package:poolato/utilities/reminder_utilities.dart';

Map<String, dynamic> _reminder(String id, String type, String targetId, {int offsetDays = 1, String time = '21:00'}) => {
      'id': id,
      'target': {'type': type, 'id': targetId},
      'offsetDays': offsetDays,
      'time': time,
      'date': null,
    };

void main() {
  // 1405/10/6
  final now = DateTime(2026, 12, 27, 12);

  List<ReminderGroup> groupsOf(List<Map<String, dynamic>> reminders) => getReminderGroups(
        reminders,
        now: now,
        loans: [
          {
            'id': 'l1',
            'title': 'ماشین',
            'firstPayDate': '1405/9/10',
            'totalPaymentsCount': 12,
            'paidPayments': [1],
          },
          {
            'id': 'l2',
            'title': 'تسویه‌شده',
            'firstPayDate': '1405/9/10',
            'totalPaymentsCount': 2,
            'paidPayments': [1, 2],
          },
        ],
        checks: [
          {'id': 'c1', 'type': 'income', 'idNumber': '45', 'due': '1405/11/1', 'status': 'in_progress'},
          {'id': 'c2', 'type': 'expense', 'due': '1405/11/1', 'status': 'collected'},
          {'id': 'c3', 'type': 'expense', 'due': '1405/11/1', 'isDeleted': true},
        ],
        contacts: [
          {
            'id': 'p1',
            'name': 'رضا',
            'dues': [
              {'id': 'd1', 'date': '1405/10/1'},
            ],
          },
        ],
        notes: [
          {'id': 'n1', 'text': 'بیمه', 'due': '1405/12/1', 'status': 'active'},
        ],
      );

  group('getReminderGroups', () {
    final groups = groupsOf([
      _reminder('r1', 'note', 'n1'),
      _reminder('r2', 'daily', 'daily', offsetDays: 0, time: '14:00'),
      _reminder('r3', 'daily', 'daily', offsetDays: 0, time: '09:00'),
      _reminder('r4', 'loan', 'l1'),
      _reminder('r5', 'loan', 'l2'),
      _reminder('r6', 'check', 'c1'),
      _reminder('r7', 'check', 'c2'),
      _reminder('r8', 'check', 'c3'),
      _reminder('r9', 'debt', 'd1'),
      _reminder('r10', 'loan', 'gone'),
    ]);
    final rows = {
      for (final g in groups)
        for (final i in g.items) i.reminder['id']: i,
    };

    test('groups by type, daily first and sorted by time', () {
      expect(groups.map((g) => g.key), ['daily', 'loan', 'check', 'debt', 'note']);
      expect(groups.first.items.map((i) => i.label), ['هر روز · 09:00', 'هر روز · 14:00']);
    });

    test('leaves out reminders whose item is gone', () {
      expect(rows.containsKey('r8'), isFalse);
      expect(rows.containsKey('r10'), isFalse);
    });

    test('marks the ones that will not fire again', () {
      expect({for (final e in rows.entries) e.key: e.value.state}, {
        'r3': '',
        'r2': '',
        'r4': '',
        'r5': 'غیرفعال',
        'r6': '',
        'r7': 'غیرفعال',
        'r9': 'گذشته',
        'r1': '',
      });
    });

    test('links to the item, a daily one to nothing', () {
      expect(rows['r2']!.route, isNull);
      expect(rows['r9']!.route, '/tools/debt/p1');
    });

    test('is empty without reminders', () => expect(groupsOf([]), isEmpty));
  });

  group('daily reminders', () {
    Map<String, dynamic> daily(String time) => _reminder(time, 'daily', 'daily', time: time);

    test('three at most, five for an item', () {
      final three = ['09:00', '14:00', '21:00'].map(daily).toList();
      expect(canAddReminder(three.sublist(0, 2), isDaily: true), isTrue);
      expect(canAddReminder(three, isDaily: true), isFalse);
      expect(canAddReminder(three), isTrue);
    });

    test('a new one starts on a free time', () {
      expect(getFreeDailyTime([]), '21:00');
      expect(getFreeDailyTime([daily('21:00')]), '14:00');
    });

    test('the form list, with no target, keeps its label', () {
      expect(getReminderLabel({'offsetDays': 0, 'time': '10:00'}), 'روز سررسید · 10:00');
    });
  });
}
