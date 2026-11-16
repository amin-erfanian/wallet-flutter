// Expected values were produced by the real jalaali-js and the Vue utility
// files (client/src/utilities/*.js) under node.
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/libs/jalaali.dart' as jalaali;
import 'package:poolato/utilities/compare_jalaali_date_utilities.dart';
import 'package:poolato/utilities/get_formatted_date.dart';
import 'package:poolato/utilities/get_period_type_filter_range.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/utilities/period_context_manager.dart';
import 'package:poolato/utilities/remove_date_padding_utilities.dart';

void main() {
  group('jalaali-js port', () {
    test('toJalaali', () {
      const vectors = [
        [2024, 3, 20, 1403, 1, 1], [2024, 3, 19, 1402, 12, 29], //
        [2025, 3, 21, 1404, 1, 1], [2026, 11, 16, 1405, 8, 25],
        [1990, 1, 1, 1368, 10, 11], [2000, 2, 29, 1378, 12, 10],
        [2017, 3, 20, 1395, 12, 30], [2023, 12, 31, 1402, 10, 10],
        [1950, 6, 15, 1329, 3, 25], [2060, 8, 8, 1439, 5, 18],
      ];
      for (final v in vectors) {
        final r = jalaali.toJalaaliYmd(v[0], v[1], v[2]);
        expect([r.jy, r.jm, r.jd], v.sublist(3), reason: '$v');
      }
    });

    test('toGregorian (no validation, rolls over like JS)', () {
      const vectors = [
        [1403, 12, 30, 2025, 3, 20], [1403, 1, 1, 2024, 3, 20], //
        [1399, 12, 30, 2021, 3, 20], [1405, 8, 25, 2026, 11, 16],
        [1300, 1, 1, 1921, 3, 21], [1404, 12, 30, 2026, 3, 21],
      ];
      for (final v in vectors) {
        final g = jalaali.toGregorian(v[0], v[1], v[2]);
        expect([g.gy, g.gm, g.gd], v.sublist(3), reason: '$v');
      }
    });

    test('leap years', () {
      expect(
        [1399, 1400, 1403, 1404, 1407, 1408].map(jalaali.isLeapJalaaliYear),
        [true, false, true, false, false, true],
      );
      expect(jalaali.jalaaliMonthLength(1403, 12), 30);
      expect(jalaali.jalaaliMonthLength(1404, 12), 29);
    });
  });

  group('period-context-manager', () {
    test('monthly / yearly / weekly ranges', () {
      expect(getMonthlyDateRange(1403, 12, 0),
          {'from': '1403/12/1', 'to': '1403/12/30'});
      expect(getMonthlyDateRange(1403, 12, 5),
          {'from': '1403/12/6', 'to': '1404/1/5'});
      expect(getMonthlyDateRange(1404, 6, 30),
          {'from': '1404/6/31', 'to': '1404/7/30'});
      expect(getYearlyDateRange(1403, 0),
          {'from': '1403/1/1', 'to': '1403/12/30'});
      expect(getYearlyDateRange(1403, 10),
          {'from': '1403/1/11', 'to': '1404/1/10'});
      expect(getWeeklyDateRange('1405/8/24', 2),
          {'from': '1405/8/26', 'to': '1405/9/2'});
      expect(initializeWeeklyContextForMonth(1405, 8), '1405/8/2');
      expect(initializeWeeklyContextForMonth(1404, 1), '1404/1/2');
      expect(shiftWeeklyContext('1405/8/24', 'next'), '1405/9/1');
      expect(shiftMonthlyContext(1404, 12, 'next'), (year: 1405, month: 1));
    });

    test('ranges relative to today', () {
      final now = DateTime(2026, 11, 16, 15); // 1405/8/25
      expect(getLast7DaysRange(now: now),
          {'from': '1405/8/18', 'to': '1405/8/25'});
      expect(getLastSalaryRange(null, now: now),
          {'from': false, 'to': '1405/8/25'});
      expect(getFromStartRange(null, now: now),
          {'from': '1300/01/01', 'to': '1405/8/25'});
      expect(
        getPeriodTypeFilterRange('monthly', from: '1405/2/10', now: now),
        {'from': '1405/2/1', 'to': '1405/2/31'},
      );
      final ctx = initializePeriodContexts(now: now);
      expect(ctx['contextYear'], 1405);
      expect((ctx['weeklyContext'] as Map)['weekStartDate'], '1405/8/2');
      expect(
        (updateContextMonth(ctx, 1)['weeklyContext'] as Map)['weekStartDate'],
        '1405/1/1',
      );
    });
  });

  group('jalaali-calculations / getFormattedDate', () {
    test('day helpers', () {
      expect(getPreviousMonthJalaali('1405/1/31'), '1404/12/29');
      expect(getPreviousMonthJalaali('1405/7/31'), '1405/6/31');
      expect(getDay('1403/12/30', 'next'), '1404/1/1');
      expect(getDay('1404/1/1', 'prev'), '1403/12/30');
      expect(getJalaaliWeekday((jy: 1405, jm: 8, jd: 25)), 2);
      expect(getFirstDayOfJalaaliWeek((jy: 1405, jm: 8, jd: 25)),
          (jy: 1405, jm: 8, jd: 23));
      expect(getLastDayOfJalaaliWeek((jy: 1405, jm: 8, jd: 25)),
          (jy: 1405, jm: 8, jd: 29));
    });

    test('relative day labels', () {
      final now = DateTime(2026, 11, 16, 15);
      expect(getDateRange('1405/8/25', now: now), 'امروز');
      expect(getDateRange('1405/8/26', now: now), 'فردا');
      expect(getDateRange('1405/8/24', now: now), 'دیروز');
      expect(getDateRange('1405/8/30', now: now), '5 روز بعد');
      expect(getDateRange('1405/8/20', now: now), '5 روز قبل');
    });

    test('formatting', () {
      expect(formatJalaaliFullDate('1405/08/05'), 'سه‌شنبه 5 آبان 1405');
      expect(
        formatJalaaliFullDate('1405/8/5', showDayName: false, showYear: false),
        '5 آبان',
      );
      expect(
        jalaaliDateToComparable('1405/8/25'),
        DateTime(2026, 11, 16).millisecondsSinceEpoch,
      );
      final now = DateTime(2026, 11, 16, 15);
      expect(getDayNameAndDateFromGregorian('1405/8/25', now: now), 'امروز');
      expect(getDayNameAndDateFromGregorian('1405/8/24', now: now),
          'یکشنبه، 1405/8/24');
      expect(compareJalaaliDates('1405/8/2', '1405/10/1') < 0, isTrue);
      expect(removeDatePadding('1405/08/05'), '1405/8/5');
    });
  });
}
