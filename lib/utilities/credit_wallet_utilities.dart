// Port of utilities/credit-wallet.utilities.js.
import 'dart:math' as math;

import '../constants/credit_wallets.dart';
import '../libs/jalaali.dart' show jalaaliMonthLength;
import 'data_convertor_utilities.dart';
import 'get_formatted_date.dart';
import 'js_values.dart';
import 'persian_to_english_digits_utilities.dart';

const int _msPerDay = 24 * 60 * 60 * 1000;

bool isCreditWallet(Object? resource) =>
    resource is Map && resource['type'] == 'credit' && resource['credit'] is Map;

/// A stored whole number (a day, a count), or [orElse] without one.
int creditInt(Object? value, [int orElse = 0]) {
  final n = jsNumber(value);
  return value == null || n.isNaN ? orElse : n.toInt();
}

/// `credit.settlement`
CreditSettlement settlementOf(Object? credit) {
  final settlement = credit is Map ? credit['settlement'] : null;
  return settlement is Map
      ? (fromDay: creditInt(settlement['fromDay'], 1), toDay: creditInt(settlement['toDay'], 5))
      : (fromDay: 1, toDay: 5);
}

/// The kinds of { monthly, installment } that aren't null, monthly first.
List<String> getCreditKinds(Map? credits) => [
      for (final kind in creditKinds)
        if (credits?[kind] != null) kind,
    ];

/// "ماهانه و اقساطی", or the one kind it has.
String getCreditKindsText(Map? credits) =>
    [for (final kind in getCreditKinds(credits)) creditKindLabels[kind]].join(' و ');

/// How much of a credit is left, 0 to 100.
int getRemainingPercent({required num remaining, required num limit}) =>
    limit == 0 ? 0 : math.min(100, math.max(0, jsRound(remaining / limit * 100).toInt()));

List<int> _split(String date) => [for (final part in date.split('/')) int.tryParse(part) ?? 0];

/// The 1st of the month [months] after (or before) a Jalaali date's month.
String getMonthStart(String date, int months) {
  final p = _split(date);
  final monthIndex = p[0] * 12 + (p[1] - 1) + months;
  return '${(monthIndex / 12).floor()}/${monthIndex % 12 + 1}/1';
}

/// "1 تا 5 بهمن": the settlement days, in the month of [date]; "5 بهمن" when
/// it's one day.
String formatSettlementRange(String date, CreditSettlement settlement) {
  final p = _split(date);
  final lastDay = math.min(settlement.toDay, jalaaliMonthLength(p[0], p[1]));
  final lastDayText = formatJalaaliFullDate('${p[0]}/${p[1]}/$lastDay', showDayName: false, showYear: false);
  return settlement.fromDay < lastDay ? '${settlement.fromDay} تا $lastDayText' : lastDayText;
}

/// Whole days from one Jalaali date to another; negative when it's past.
int getDaysBetween(String from, String to) =>
    // rounded, since a DST change makes a day 23 or 25 hours long
    ((jalaaliDateToComparable(to) - jalaaliDateToComparable(from)) / _msPerDay).round();

num toAmountNumber(Object? value) {
  final n = jsNumber(removeCommas(value));
  return n.isNaN ? 0 : jsNum(n);
}

final RegExp _digits = RegExp(r'^(?!0)[0-9]*$');

/// A typed amount (Persian digits allowed) with thousands commas, or null
/// when it isn't a valid one and the old value should stay.
String? parseTypedAmount(String rawValue, [int maxDigits = 12]) {
  final value = persianToEnglishDigits(removeCommas(rawValue) ?? '');
  if (!_digits.hasMatch(value) || value.length > maxDigits) return null;
  return formatNumberWithCommas(value);
}
