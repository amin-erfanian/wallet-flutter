// Port of utilities/reminder-list.utilities.js: every reminder by the type
// of its item, for the all-reminders page.
import '../constants/reminder.dart';
import 'js_values.dart';
import 'rec.dart';
import 'reminder_utilities.dart';

const int _farYears = 100;

// a contact's dues: a list, or a single one from older versions
List<Rec> _toList(Object? dues) => [
      for (final due in dues is List ? dues : [dues])
        if (due is Map) Map<String, dynamic>.from(due),
    ];

typedef _Target = ({
  Object? id,
  String title,
  String? route,
  // a one-time item's due date
  String? due,
  List<ReminderOccurrence> Function(List<Rec> list, ReminderWindow window)? occurrences,
});

// The items reminders can belong to, by type: each one's id, its title in
// the list, its page and, for a one-time item, its due date
Map<String, List<_Target>> _getTargets({
  required List<Rec> loans,
  required List<Rec> checks,
  required List<Rec> contacts,
  required List<Rec> notes,
  required List<Rec> creditWallets,
}) =>
    {
      'daily': [
        (id: DAILY_TARGET['id'], title: 'ثبت تراکنش‌های روز', route: null, due: null, occurrences: null),
      ],
      'loan': [
        for (final loan in loans)
          (
            id: loan['id'],
            title: '${loan['title'] ?? ''}',
            route: '/tools/loan/${loan['id']}',
            due: null,
            occurrences: (list, window) => getLoanReminderOccurrences(loan, list, window),
          ),
      ],
      // they go on for every month's bill, so none is ever past
      'credit': [
        for (final wallet in creditWallets)
          (
            id: wallet['id'],
            title: '${wallet['name'] ?? ''}',
            route: '/tools/resources/credit/${wallet['id']}',
            due: null,
            occurrences: null,
          ),
      ],
      'check': [
        for (final check in checks)
          (
            id: check['id'],
            title: getCheckReminderSubtitle(check),
            route: '/tools/check/${check['id']}',
            due: check['due'] as String?,
            occurrences: (list, window) => getCheckReminderOccurrences(check, list, window),
          ),
      ],
      'debt': [
        for (final contact in contacts)
          for (final due in _toList(contact['dues']))
            (
              id: due['id'],
              title: getDueReminderSubtitle(contact, due),
              route: '/tools/debt/${contact['id']}',
              due: due['date'] as String?,
              occurrences: (list, window) => getDueReminderOccurrences(due, list, window),
            ),
      ],
      'note': [
        for (final note in notes)
          (
            id: note['id'],
            title: getNoteReminderSubtitle(note),
            route: '/tools/notes',
            due: note['due'] as String?,
            occurrences: (list, window) => getNoteReminderOccurrences(note, list, window),
          ),
      ],
    };

const List<({String key, String title, String icon})> _groups = [
  (key: 'daily', title: 'روزانه', icon: 'clock.outline'),
  (key: 'loan', title: 'وام و قسط', icon: 'loan.outline'),
  (key: 'credit', title: 'کیف اعتباری', icon: 'credit-card'),
  (key: 'check', title: 'چک', icon: 'check.outline'),
  (key: 'debt', title: 'بدهی و طلب', icon: 'people.outline'),
  (key: 'note', title: 'یادداشت', icon: 'note.outline'),
];

/// One row: [state] is why the reminder won't fire again (its time passed,
/// or the item is settled, paid or done), or empty.
typedef ReminderListItem = ({Rec reminder, String title, String label, String? route, String state});
typedef ReminderGroup = ({String key, String title, String icon, List<ReminderListItem> items});

/// Types with none are left out, and so are reminders whose item is gone:
/// they never fire.
List<ReminderGroup> getReminderGroups(
  List<Rec> reminders, {
  required List<Rec> loans,
  required List<Rec> checks,
  required List<Rec> contacts,
  required List<Rec> notes,
  List<Rec> creditWallets = const [],
  DateTime? now,
}) {
  final from = now ?? DateTime.now();
  final ReminderWindow window =
      (from: from, to: DateTime(from.year + _farYears, from.month, from.day, from.hour, from.minute));
  List<Rec> live(List<Rec> items) => [for (final i in items) if (!jsTruthy(i['isDeleted'])) i];
  final targets = _getTargets(
    loans: live(loans),
    checks: live(checks),
    contacts: live(contacts),
    notes: live(notes),
    creditWallets: live(creditWallets),
  );

  final byTarget = <String, List<Rec>>{};
  for (final reminder in reminders) {
    final target = reminder['target'] as Map?;
    byTarget.putIfAbsent('${target?['type']}:${target?['id']}', () => []).add(reminder);
  }

  String stateOf(_Target target, Rec reminder) {
    final occurrences = target.occurrences;
    if (occurrences == null || occurrences([reminder], window).isNotEmpty) return '';
    return isReminderPast(target.due, reminder, now: from) ? 'گذشته' : 'غیرفعال';
  }

  final groups = <ReminderGroup>[];
  for (final group in _groups) {
    final items = <ReminderListItem>[
      for (final target in targets[group.key]!)
        for (final reminder in sortReminders(byTarget['${group.key}:${target.id}'] ?? const [], target.due))
          (
            reminder: reminder,
            title: target.title,
            label: getReminderLabel(reminder),
            route: target.route,
            state: stateOf(target, reminder),
          ),
    ];
    if (items.isNotEmpty) groups.add((key: group.key, title: group.title, icon: group.icon, items: items));
  }
  return groups;
}
