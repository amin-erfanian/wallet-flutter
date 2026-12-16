// Port of client/src/test/frequent-categories.test.js, plus
// getTimeDifference / parseStoredDate.
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/libs/http.dart';
import 'package:poolato/utilities/frequent_categories_utilities.dart';
import 'package:poolato/utilities/get_time_difference_utilities.dart';
import 'package:poolato/utilities/persian_digits.dart';

// 1405/09/06 (2026-11-27), noon
final int _now = DateTime(2026, 11, 27, 12).millisecondsSinceEpoch;

int _nextId = 0;
Map<String, dynamic> _tx(String category, String date, [Map<String, dynamic> fields = const {}]) => {
      'id': 'tx-${++_nextId}',
      'type': 'expense',
      'category': category,
      'date': date,
      ...fields,
    };
List<Map<String, dynamic>> _repeat(int count, Map<String, dynamic> Function() make) =>
    [for (var i = 0; i < count; i++) make()];

const _ids = {'food', 'food-bakery', 'rent', 'taxi', 'salary'};
FrequentCategoryIds _rank(List<Map<String, dynamic>> transactions) =>
    calculateFrequentCategoryIds(transactions, _ids, now: _now);

void main() {
  group('calculateFrequentCategoryIds', () {
    test('ranks a sub category on its own, apart from its head category', () {
      final r = _rank([
        ..._repeat(3, () => _tx('food-bakery', '1405/09/05')),
        _tx('food', '1405/09/05'),
      ]);
      expect(r['expense'], ['food-bakery', 'food']);
    });

    test('a few recent uses outrank many old ones', () {
      final r = _rank([
        ..._repeat(6, () => _tx('rent', '1405/03/01')),
        ..._repeat(3, () => _tx('taxi', '1405/09/01')),
      ]);
      expect(r['expense'], ['taxi', 'rent']);
    });

    test('a sparse history still ranks by its old uses', () {
      final r = _rank([
        ..._repeat(2, () => _tx('rent', '1404/01/10')),
        _tx('taxi', '1404/01/10'),
      ]);
      expect(r['expense'], ['rent', 'taxi']);
    });

    test('ranks by the transaction date, not when it was edited', () {
      final r = _rank([
        _tx('rent', '1405/01/01', {'lastModified': _now}),
        _tx('taxi', '1405/09/05', {'lastModified': 0}),
      ]);
      expect(r['expense'], ['taxi', 'rent']);
    });

    test('a future dated transaction counts as used today', () {
      final r = _rank([
        _tx('rent', '1406/09/05'),
        ..._repeat(2, () => _tx('taxi', '1405/09/06')),
      ]);
      expect(r['expense'], ['taxi', 'rent']);
    });

    test('skips deleted transactions and categories that cannot be picked', () {
      final r = _rank([
        ..._repeat(3, () => _tx('rent', '1405/09/05', {'isDeleted': true})),
        _tx('removed-category', '1405/09/05'),
        _tx('taxi', '1405/09/01'),
        _tx('salary', '1405/09/01', {'type': 'income'}),
      ]);
      expect(r['expense'], ['taxi']);
      expect(r['income'], ['salary']);
    });

    test('a populated category object counts by its id; keeps the top 5', () {
      final r = calculateFrequentCategoryIds(
        [
          _tx('x', '1405/09/01')..['category'] = {'id': 'rent'},
          for (final c in ['a', 'b', 'c', 'd', 'e', 'f']) _tx(c, '1405/09/01'),
        ],
        {'rent', 'a', 'b', 'c', 'd', 'e', 'f'},
        now: _now,
      );
      expect(r['expense'], ['rent', 'a', 'b', 'c', 'd']);
    });
  });

  group('getTimeDifference', () {
    final now = DateTime(2026, 12, 16, 12);
    String diff(Duration d) => getTimeDifference(now.subtract(d), now);

    test('phrases', () {
      expect(getTimeDifference(null, now), '-');
      expect(diff(const Duration(seconds: 30)), 'کمتر از یک دقیقه قبل');
      expect(diff(const Duration(minutes: 5)), '5 دقیقه قبل');
      expect(diff(const Duration(hours: 2)), '2 ساعت قبل');
      expect(diff(const Duration(hours: 2, minutes: 7)), '2 ساعت و 7 دقیقه قبل');
      expect(diff(const Duration(days: 3)), '3 روز قبل');
      expect(diff(const Duration(days: 3, hours: 4)), '3 روز و 4 ساعت قبل');
      expect(diff(const Duration(days: 65)), '2 ماه قبل');
    });

    test('reads the stored formats', () {
      final t = DateTime(2026, 12, 16, 10, 5);
      expect(parseStoredDate(t.toString()), t);
      expect(parseStoredDate('${t.millisecondsSinceEpoch}'), t);
      // the Vue app stored `new Date()` as its toString()
      expect(
        parseStoredDate('Wed Dec 16 2026 10:05:00 GMT+0330 (Iran Standard Time)')!.toUtc(),
        DateTime.utc(2026, 12, 16, 6, 35),
      );
    });
  });

  test('toPersianDigits', () {
    expect(toPersianDigits(1405), '۱۴۰۵');
    expect(toPersianDigits(30), '۳۰');
  });

  test('only session error codes end the session', () {
    expect(sessionErrorCodes, ['INVALID_TOKEN', 'INVALID_ACCESS']);
  });
}
