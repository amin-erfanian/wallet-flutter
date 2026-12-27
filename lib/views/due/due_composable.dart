// Port of views/due/due.composable.js: everything with a due date, grouped
// by its day in date order: notes, checks, debts with an old-style due date,
// contacts' settlement dues and loan installments; and the search over them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/check.dart';
import '../../stores/check/check_notifier.dart';
import '../../stores/contacts/contacts_notifier.dart';
import '../../stores/debt/debt_notifier.dart';
import '../../stores/loan/loan_notifier.dart';
import '../../stores/note/note_notifier.dart';
import '../../utilities/debt_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';

class DueGroup {
  const DueGroup({
    required this.date,
    this.installments = const [],
    this.debts = const [],
    this.debtDues = const [],
    this.checks = const [],
    this.notes = const [],
  });

  /// 'jy/jm/jd'
  final String date;
  final List<Rec> installments;
  final List<Rec> debts;
  final List<Rec> debtDues;
  final List<Rec> checks;
  final List<Rec> notes;

  bool get isEmpty =>
      installments.isEmpty && debts.isEmpty && debtDues.isEmpty && checks.isEmpty && notes.isEmpty;
}

const String _persianDigits = '۰۱۲۳۴۵۶۷۸۹';
const String _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

/// Case, Persian/Arabic digits and the Arabic ی/ک don't matter when searching
String normalizeSearchText(Object? value) => '${value ?? ''}'
    .toLowerCase()
    .replaceAllMapped(RegExp('[۰-۹]'), (m) => '${_persianDigits.indexOf(m[0]!)}')
    .replaceAllMapped(RegExp('[٠-٩]'), (m) => '${_arabicDigits.indexOf(m[0]!)}')
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .trim();

/// Every group, in date order.
final dueGroupsProvider = Provider<List<DueGroup>>((ref) {
  final notes = ref.watch(noteProvider).sortedNotes;
  final checks = ref.watch(checkProvider.select((s) => s.checks));
  final debts = ref.watch(debtProvider).sortedDebts;
  final contactsState = ref.watch(contactsProvider);
  final loans = ref.watch(loanProvider);

  final groups = <String, ({List<Rec> installments, List<Rec> debts, List<Rec> debtDues, List<Rec> checks, List<Rec> notes})>{};
  ({List<Rec> installments, List<Rec> debts, List<Rec> debtDues, List<Rec> checks, List<Rec> notes}) on(Object? date) =>
      groups.putIfAbsent('$date', () => (installments: [], debts: [], debtDues: [], checks: [], notes: []));

  for (final note in notes) {
    on(note['due']).notes.add(note);
  }

  for (final check in CheckState(checks: checks).sortedChecks) {
    on(check['due']).checks.add(check);
  }

  // only the due dates older versions set; a debt's own date isn't one
  for (final debt in debts.where(hasLegacyDueDate)) {
    final contact = contactsState.contactById(debt['contact']);
    on(debt['due']).debts.add({
      ...debt,
      'contactId': debt['contact'],
      'contact': contact?['name'],
      // shown like on the debts page
      'contactIcon': contact?['icon'],
      'contactColor': contact?['color'],
    });
  }

  for (final contact in contactsState.contacts) {
    for (final (index, due) in dueListOf(contact).indexed) {
      final date = due['date'];
      if (!jsTruthy(date)) continue;
      on(date).debtDues.add({
        'id': jsTruthy(due['id']) ? due['id'] : '${contact['id']}-due-$index',
        'date': date,
        'contactId': contact['id'],
        'contact': jsTruthy(contact['name']) ? contact['name'] : '-',
        'contactIcon': contact['icon'],
        'contactColor': contact['color'],
        'description': due['description'] ?? '',
        'amount': due['amount'] ?? '',
        'currency': due['currency'] ?? '',
      });
    }
  }

  for (final month in loans.loanPaymentsByMonth) {
    for (final payment in month.payments) {
      on(payment['date']).installments.add(payment);
    }
  }

  final entries = groups.entries.toList();
  final order = [for (final (i, e) in entries.indexed) (jalaaliDateKey(e.key), i)]
    ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [
    // a broken date has no day to show it under
    for (final (_, i) in order.where((e) => e.$1 != 0))
      DueGroup(
        date: entries[i].key,
        installments: entries[i].value.installments,
        debts: entries[i].value.debts,
        debtDues: entries[i].value.debtDues,
        checks: entries[i].value.checks,
        notes: entries[i].value.notes,
      ),
  ];
});

/// Only the items whose text matches [searchQuery], still by date.
List<DueGroup> searchDueGroups(List<DueGroup> groups, String searchQuery) {
  final query = normalizeSearchText(searchQuery);
  if (query.isEmpty) return groups;

  List<Rec> matching(List<Rec> items, List<Object?> Function(Rec) textOf) => [
        for (final item in items)
          if (textOf(item).any((text) => normalizeSearchText(text).contains(query))) item,
      ];

  return [
    for (final group in groups)
      DueGroup(
        date: group.date,
        installments: matching(group.installments, (i) => [i['title']]),
        // contact is the contact's name here
        debts: matching(group.debts, (d) => [d['contact'], d['description']]),
        debtDues: matching(group.debtDues, (d) => [d['contact'], d['description']]),
        checks: matching(
          group.checks,
          (c) => [
            (c['bank'] as Map?)?['nameFA'],
            (c['bank'] as Map?)?['nameEN'],
            c['idNumber'],
            CHECK_STATUS_MAPPER[c['status']],
            c['description'],
            for (final contact in (c['contacts'] as List? ?? const [])) (contact as Map)['name'],
          ],
        ),
        notes: matching(group.notes, (n) => [n['text']]),
      ),
  ].where((group) => !group.isEmpty).toList();
}

/// From today on.
bool isRemainingDue(DueGroup group) => jalaaliDateKey(group.date) >= jalaaliDateKey(getCurrentJalaaliDateTime());
