// Port of utilities/reminder.utilities.js: reminder labels, ordering, fire
// dates, the occurrences of each item type's reminders in a window, and the
// notification texts. Amounts show like everywhere in the app: toman and
// rial in the main unit of the two ([MainCurrency]; a missing currency is
// the main one).
import '../composables/use_main_currency.dart';
import '../constants/reminder.dart';
import '../libs/jalaali.dart' as jalaali;
import 'credit_bill_utilities.dart';
import 'data_convertor_utilities.dart';
import 'get_formatted_date.dart';
import 'js_values.dart';
import 'loan_installments_utilities.dart';
import 'loan_schedule_utilities.dart';
import 'rec.dart';

// "12,000,000 تومان"
String _formatMoney(MainCurrency main, Object? amount, Object? currency) {
  final n = jsNumber(removeCommas('${amount ?? 0}'));
  final shown = main.toMainUnit(n.isNaN ? 0 : n, jsTruthy(currency) ? currency : main.mainCurrency?['name']);
  final shownNumber = jsNumber(shown.amount);
  final rounded = jsNum(jsRound((shownNumber.isNaN ? 0 : shownNumber) * 100) / 100);
  return '${formatNumberWithCommas(jsNumberToString(rounded))} ${shown.currency ?? ''}'.trim();
}

String _trimmed(Object? v) => v is String ? v.trim() : '';

// ------------------------------------------------------------ labels

/// "روز سررسید", "1 هفته قبل", "2 روز قبل"
String getOffsetLabel(Object? offsetDays) {
  if (offsetDays == 0) return 'روز سررسید';
  if (offsetDays == 7) return '1 هفته قبل';
  return '$offsetDays روز قبل';
}

/// "2 روز قبل · 21:00", or "9 دی · 18:30" for one on a date of its own:
/// one row of the reminders list. A daily one is "هر روز · 21:00".
String getReminderLabel(Rec reminder) {
  if ((reminder['target'] as Map?)?['type'] == 'daily') return 'هر روز · ${reminder['time']}';
  final date = reminder['date'];
  final day = jsTruthy(date)
      ? formatJalaaliFullDate('$date', showDayName: false, showYear: false)
      : getOffsetLabel(reminder['offsetDays']);
  return '$day · ${reminder['time']}';
}

/// "1 روز قبل از هر قسط، ساعت 21:00" or "چهارشنبه 9 دی، ساعت 18:30", the
/// line under the add form; with no [dueNoun], "1 روز قبل، ساعت 21:00".
String getReminderSentence(Rec reminder, [String? dueNoun]) {
  final date = reminder['date'];
  final time = reminder['time'];
  if (jsTruthy(date)) return '${formatJalaaliFullDate('$date', showYear: false)}، ساعت $time';
  final offsetDays = reminder['offsetDays'];
  if (dueNoun == null || dueNoun.isEmpty) return '${getOffsetLabel(offsetDays)}، ساعت $time';
  return offsetDays == 0
      ? 'روز سررسید $dueNoun، ساعت $time'
      : '${getOffsetLabel(offsetDays)} از $dueNoun، ساعت $time';
}

/// "تمدید بیمه ماشین · شنبه 12 دی 1405", under the reminder form's title.
String getNoteReminderSubtitle(Rec? note) {
  final due = formatJalaaliFullDate(note?['due'] as String?);
  final text = _trimmed(note?['text']).split('\n').first;
  return text.isNotEmpty ? '$text · $due' : due;
}

/// "پرداختی · 458217 · سه‌شنبه 15 دی 1405", under the reminder form's title.
String getCheckReminderSubtitle(Rec? check) {
  final due = formatJalaaliFullDate(check?['due'] as String?);
  final type = check?['type'] == 'income' ? 'دریافتی' : 'پرداختی';
  return [type, check?['idNumber'], due].where(jsTruthy).join(' · ');
}

/// "ماشین · موعد هر قسط، روز 10 ماه", under the reminder form's title.
String getLoanReminderSubtitle(Rec? loan) {
  if (loan == null || !jsTruthy(loan['firstPayDate'])) return '';
  final paymentPeriod = loan['paymentPeriod'] as Map?;
  final everyNumber = jsNumber(paymentPeriod?['every']);
  final every = everyNumber.isNaN || everyNumber == 0 ? 1 : jsNum(everyNumber);
  final period = paymentPeriod?['period'] as Map?;
  final unit = jsTruthy(period?['value']) ? '${period!['value']}' : 'month';
  final unitName = jsTruthy(period?['name']) ? '${period!['name']}' : 'ماه';

  // "دوشنبه 10 آذر 1404" → ['دوشنبه', '10', 'آذر', '1404']
  final parts = formatJalaaliFullDate('${loan['firstPayDate']}').split(' ');
  String at(int i) => i < parts.length ? parts[i] : 'undefined';
  final weekday = at(0), day = at(1), month = at(2);
  final anchor = switch (unit) {
        'day' => every > 1 ? 'هر $every روز' : 'هر روز',
        'week' => every > 1 ? 'هر $every هفته، $weekday' : '$weekdayها',
        'month' => every > 1 ? 'هر $every ماه، روز $day' : 'روز $day ماه',
        'year' => every > 1 ? 'هر $every سال، $day $month' : '$day $month',
        _ => null,
      } ??
      'هر $every $unitName';

  final due = 'موعد هر قسط، $anchor';
  final title = _trimmed(loan['title']);
  return title.isNotEmpty ? '$title · $due' : due;
}

// ------------------------------------------------------------ time

String _pad(Object? value) => '$value'.padLeft(2, '0');

String toTimeString(({int hour, int minute}) time) => '${_pad(time.hour)}:${_pad(time.minute)}';

({int hour, int minute}) parseTime(Object? time) {
  final parts = '$time'.split(':');
  int at(int i) {
    if (i >= parts.length) return 0;
    final n = jsNumber(parts[i]);
    return n.isNaN ? 0 : n.toInt();
  }

  return (hour: at(0), minute: at(1));
}

// ------------------------------------------------------------ lists

const int _day = 24 * 60 * 60 * 1000;

int _toDayNumber(String jalaaliDate) {
  final p = [for (final n in jalaali.splitJalaali(jalaaliDate)) n ?? 0];
  final g = jalaali.toGregorian(p[0], p[1], p[2]);
  return (DateTime.utc(g.gy, g.gm, g.gd).millisecondsSinceEpoch / _day).round();
}

// days from the reminder to the due date; a dated one with no due date to
// measure from counts as the furthest
num _daysBefore(Rec reminder, String? dueDate) {
  if (!jsTruthy(reminder['date'])) return jsNumber(reminder['offsetDays']);
  if (dueDate == null || dueDate.isEmpty) return double.infinity;
  return _toDayNumber(dueDate) - _toDayNumber('${reminder['date']}');
}

/// Furthest before the due date first, then by time: the order they fire in.
List<Rec> sortReminders(List<Rec> reminders, [String? dueDate]) {
  final indexed = [for (var i = 0; i < reminders.length; i++) (i, reminders[i])];
  indexed.sort((x, y) {
    final a = x.$2, b = y.$2;
    final daysA = _daysBefore(a, dueDate);
    final daysB = _daysBefore(b, dueDate);
    if (daysA != daysB) return daysA > daysB ? -1 : 1;
    final byDate = '${a['date'] ?? ''}'.compareTo('${b['date'] ?? ''}');
    if (byDate != 0) return byDate;
    final byTime = '${a['time']}'.compareTo('${b['time']}');
    return byTime != 0 ? byTime : x.$1 - y.$1;
  });
  return [for (final e in indexed) e.$2];
}

/// (a.date || null) === (b.date || null) && (a.date || a.offsetDays === b.offsetDays) && a.time === b.time
bool isSameReminder(Rec a, Rec b) {
  final dateA = jsTruthy(a['date']) ? a['date'] : null;
  final dateB = jsTruthy(b['date']) ? b['date'] : null;
  return dateA == dateB && (jsTruthy(a['date']) || a['offsetDays'] == b['offsetDays']) && a['time'] == b['time'];
}

/// Another reminder of the list (not the one being edited) already fires then.
bool hasDuplicateReminder(List<Rec> reminders, Rec candidate) =>
    reminders.any((r) => r['id'] != candidate['id'] && isSameReminder(r, candidate));

/// [max]: how many it can have, when not the usual number.
bool canAddReminder(List<Object?> reminders, {bool isDaily = false, int? max}) =>
    reminders.length < (max ?? (isDaily ? MAX_DAILY_REMINDERS : MAX_REMINDERS));

/// A new daily reminder's time: one that isn't taken yet.
String getFreeDailyTime(List<Rec> reminders) => DAILY_DEFAULT_TIMES.firstWhere(
      (time) => !reminders.any((reminder) => reminder['time'] == time),
      orElse: () => DAILY_DEFAULT_TIMES.first,
    );

// ------------------------------------------------------------ scheduling

/// When a reminder fires for a due date: offsetDays before it, at its time.
DateTime getFireDate(String jalaaliDate, {required Object? offsetDays, required Object? time}) {
  final p = [for (final n in jalaali.splitJalaali(jalaaliDate)) n ?? 0];
  final g = jalaali.toGregorian(p[0], p[1], p[2]);
  final t = parseTime(time);
  final offset = jsNumber(offsetDays);
  return DateTime(g.gy, g.gm, g.gd - (offset.isNaN ? 0 : offset.toInt()), t.hour, t.minute);
}

/// When a one-time item's reminder fires: on its own date if it has one,
/// else offsetDays before the due date.
DateTime getReminderFireDate(String dueDate, Rec reminder) {
  final hasDate = jsTruthy(reminder['date']);
  return getFireDate(hasDate ? '${reminder['date']}' : dueDate,
      offsetDays: hasDate ? 0 : reminder['offsetDays'], time: reminder['time']);
}

/// A one-time item's reminder that already fired.
bool isReminderPast(String? dueDate, Rec reminder, {DateTime? now}) =>
    dueDate != null && dueDate.isNotEmpty && !getReminderFireDate(dueDate, reminder).isAfter(now ?? DateTime.now());

typedef ReminderWindow = ({DateTime from, DateTime to});

/// A reminder firing: for a loan with its installment [number] and [date].
class ReminderOccurrence {
  const ReminderOccurrence({required this.reminder, required this.fireAt, this.number, this.date});
  final Rec reminder;
  final DateTime fireAt;
  final int? number;
  final String? date;
}

bool _inWindow(DateTime fireAt, ReminderWindow window) => fireAt.isAfter(window.from) && !fireAt.isAfter(window.to);

/// Every time the loan's reminders fire between from and to: one per
/// reminder and unpaid installment.
List<ReminderOccurrence> getLoanReminderOccurrences(Rec? loan, List<Rec> reminders, ReminderWindow window) {
  if (loan == null || loan['isDeleted'] == true || reminders.isEmpty) return const [];

  final totalNumber = jsNumber(loan['totalPaymentsCount']);
  final total = totalNumber.isNaN ? 0 : totalNumber.toInt();
  final paid = {for (final n in (loan['paidPayments'] as List? ?? const [])) n is num ? n.toInt() : n};
  num maxOffset = double.negativeInfinity;
  for (final r in reminders) {
    final o = jsNumber(r['offsetDays']);
    if (o > maxOffset) maxOffset = o;
  }
  final occurrences = <ReminderOccurrence>[];

  for (var number = 1; number <= total; number++) {
    final date = getInstallmentDate(loan, number);
    final due = getFireDate(date, offsetDays: 0, time: '00:00');

    // dates only grow: once the earliest reminder is past the window, stop
    if (due.millisecondsSinceEpoch - maxOffset * _day > window.to.millisecondsSinceEpoch) break;
    if (paid.contains(number)) continue;

    for (final reminder in reminders) {
      final fireAt = getFireDate(date, offsetDays: reminder['offsetDays'], time: reminder['time']);
      if (_inWindow(fireAt, window)) {
        occurrences.add(ReminderOccurrence(reminder: reminder, number: number, date: date, fireAt: fireAt));
      }
    }
  }
  return occurrences;
}

const Map<int, String> _whenText = {1: 'فردا', 7: 'یک هفته دیگه'};

String _when(num days) => _whenText[days] ?? '${jsNum(days)} روز دیگه';

typedef NotificationContent = ({String title, String body});

NotificationContent getLoanReminderContent(Rec loan, ReminderOccurrence occurrence, MainCurrency main) {
  final number = occurrence.number!;
  final detailAmount = getInstallmentDetails(loan, number)['amount'];
  final money = _formatMoney(main, jsTruthy(detailAmount) ? detailAmount : loan['amount'], loan['currency']);
  final dateText = formatJalaaliFullDate(occurrence.date, showDayName: false);
  final offsetDays = occurrence.reminder['offsetDays'];

  if (offsetDays == 0) {
    return (
      title: '💸 امروز موعد قسط ${loan['title']} است',
      body: 'قسط $number با مبلغ $money امروز سررسید میشه.',
    );
  }

  return (
    title: '💸 قسط ${loan['title']} نزدیکه!',
    body: '${_when(jsNumber(offsetDays))}، $dateText، قسط $number با مبلغ $money سررسید میشه.',
  );
}

List<ReminderOccurrence> _oneTime(String? due, List<Rec> reminders, ReminderWindow window) => [
      for (final reminder in reminders)
        if (_inWindow(getReminderFireDate(due!, reminder), window))
          ReminderOccurrence(reminder: reminder, fireAt: getReminderFireDate(due, reminder)),
    ];

num _daysLeft(String due, Rec reminder) => jsTruthy(reminder['date'])
    ? _toDayNumber(due) - _toDayNumber('${reminder['date']}')
    : jsNumber(reminder['offsetDays']);

/// The note's reminders that fire between from and to; a done note reminds
/// of nothing.
List<ReminderOccurrence> getNoteReminderOccurrences(Rec? note, List<Rec> reminders, ReminderWindow window) {
  if (note == null || note['isDeleted'] == true || note['status'] == 'done' || !jsTruthy(note['due'])) {
    return const [];
  }
  return _oneTime('${note['due']}', reminders, window);
}

NotificationContent getNoteReminderContent(Rec note, ReminderOccurrence occurrence) {
  final trimmed = _trimmed(note['text']);
  final text = trimmed.isNotEmpty ? trimmed : 'یادداشت';
  final due = '${note['due']}';
  final dateText = formatJalaaliFullDate(due, showYear: false);
  final daysLeft = _daysLeft(due, occurrence.reminder);

  if (daysLeft == 0) return (title: '📝 یادداشت امروز', body: text);
  if (daysLeft < 0) return (title: '📝 یادداشت $dateText', body: text);
  return (title: '📝 یادداشت ${_when(daysLeft)}، $dateText', body: text);
}

// A check that's settled one way or another has nothing left to remind of
const List<String> _settledCheckStatuses = ['collected', 'returned', 'bounced'];

List<ReminderOccurrence> getCheckReminderOccurrences(Rec? check, List<Rec> reminders, ReminderWindow window) {
  if (check == null ||
      check['isDeleted'] == true ||
      jsTruthy(check['isArchived']) ||
      _settledCheckStatuses.contains(check['status']) ||
      !jsTruthy(check['due'])) {
    return const [];
  }
  return _oneTime('${check['due']}', reminders, window);
}

/// "🧾 چک پرداختی فردا، 15 دی" / "12,000,000 تومان · رضا محمدی"
NotificationContent getCheckReminderContent(Rec check, ReminderOccurrence occurrence, MainCurrency main) {
  final type = check['type'] == 'income' ? 'دریافتی' : 'پرداختی';
  final due = '${check['due']}';
  final dateText = formatJalaaliFullDate(due, showYear: false);
  final daysLeft = _daysLeft(due, occurrence.reminder);

  final contacts = check['contacts'];
  final contact = contacts is List && contacts.isNotEmpty && contacts.first is Map ? contacts.first['name'] : null;
  final body = [_formatMoney(main, check['amount'], check['currency']), contact].where(jsTruthy).join(' · ');

  if (daysLeft == 0) return (title: '🧾 سررسید چک $type امروز', body: body);
  if (daysLeft < 0) return (title: '🧾 چک $type $dateText', body: body);
  return (title: '🧾 سررسید چک $type ${_when(daysLeft)}، $dateText', body: body);
}

/// A contact's settlement due date reminds until its day; the due's own id
/// is the reminders' target ({ type: 'debt' }).
List<ReminderOccurrence> getDueReminderOccurrences(Rec? due, List<Rec> reminders, ReminderWindow window) {
  if (due == null || !jsTruthy(due['date'])) return const [];
  return _oneTime('${due['date']}', reminders, window);
}

/// "🤝 سررسید تسویه با احتشام فردا، 10 دی" / the due's note.
NotificationContent getDueReminderContent(Rec? contact, Rec due, ReminderOccurrence occurrence, MainCurrency main) {
  final name = jsTruthy(contact?['name']) ? '${contact!['name']}' : 'مخاطب';
  final date = '${due['date']}';
  final dateText = formatJalaaliFullDate(date, showYear: false);
  // its amount, when it has one, then its note
  final amount = jsNumber(removeCommas('${due['amount'] ?? ''}'));
  final joined = [
    if (amount > 0) _formatMoney(main, due['amount'], due['currency']),
    _trimmed(due['description']),
  ].where((s) => s.isNotEmpty).join(' · ');
  final body = joined.isNotEmpty ? joined : 'وقت تسویه حسابه.';
  // a reminder on a day of its own counts from that day
  final daysLeft = _daysLeft(date, occurrence.reminder);

  if (daysLeft == 0) return (title: '🤝 سررسید تسویه با $name امروز', body: body);
  if (daysLeft < 0) return (title: '🤝 سررسید تسویه با $name، $dateText', body: body);
  return (title: '🤝 سررسید تسویه با $name ${_when(daysLeft)}، $dateText', body: body);
}

/// "احتشام · چهارشنبه 10 دی 1405", under the reminder form's title.
String getDueReminderSubtitle(Rec? contact, Rec? due) =>
    [contact?['name'], formatJalaaliFullDate(due?['date'] as String?)].where(jsTruthy).join(' · ');

typedef CreditReminderOccurrence = ({Rec reminder, CreditBill bill, DateTime fireAt});

/// Every time a credit wallet's reminders fire between from and to: one per
/// reminder and bill with something left to pay, counted from the bill's last
/// day.
List<CreditReminderOccurrence> getCreditReminderOccurrences(
        CreditStatement? statement, List<Rec> reminders, ReminderWindow window) =>
    [
      for (final bill in getUnpaidBills(statement))
        for (final reminder in reminders)
          if (getFireDate(bill.dueDate, offsetDays: reminder['offsetDays'], time: reminder['time']) case final fireAt
              when _inWindow(fireAt, window))
            (reminder: reminder, bill: bill, fireAt: fireAt),
    ];

/// "💳 مهلت پرداخت اسنپ‌پی: فردا، 5 بهمن" / "4,750,000 تومان برای پرداخت مانده."
NotificationContent getCreditReminderContent(Rec wallet, CreditReminderOccurrence occurrence, MainCurrency main) {
  final offsetDays = jsNumber(occurrence.reminder['offsetDays']);
  final dateText = formatJalaaliFullDate(occurrence.bill.dueDate, showDayName: false, showYear: false);
  final body = '${_formatMoney(main, occurrence.bill.remaining, wallet['currency'])} برای پرداخت مانده.';

  if (offsetDays == 0) return (title: '💳 امروز آخرین مهلت پرداخت ${wallet['name']} است', body: body);
  return (title: '💳 مهلت پرداخت ${wallet['name']}: ${_when(offsetDays)}، $dateText', body: body);
}

/// DAILY_REMINDER_CONTENT
const NotificationContent dailyReminderContent = (
  title: '⏰ تراکنش‌های امروزت رو ثبت کردی؟',
  body: 'با ثبت روزانه تراکنش‌ها، دخل و خرجت رو بهتر مدیریت کن.',
);

/// A 32-bit integer id; the same reminder and installment always get the
/// same one, so scheduling again replaces it (JS `(hash << 5) - hash + c`,
/// kept within 0x7fffffff).
int toNotificationId(String key) {
  var hash = 0;
  for (final unit in key.codeUnits) {
    // JS bitwise ops work on 32-bit ints
    hash = ((hash << 5) - hash + unit).toSigned(32);
    hash = hash & 0x7fffffff;
  }
  return hash;
}
