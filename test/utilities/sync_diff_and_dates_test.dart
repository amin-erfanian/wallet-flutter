// sync-diff cases are client/src/test/sync-diff.test.js; the relative-date
// vectors came from running client/src/utilities/getFormattedDate.js under
// node with "now" fixed to 2026-11-16 15:00 (1405/8/25).
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/sync_service/sync_diff.dart';
import 'package:poolato/utilities/get_formatted_date.dart';

void main() {
  group('diffForSync', () {
    test('takes the newer side of each record', () {
      final d = diffForSync([
        {'id': 'a', 'lastModified': 1},
        {'id': 'b', 'lastModified': 5},
        {'id': 'c', 'lastModified': 3},
      ], [
        {'id': 'a', 'lastModified': 2},
        {'id': 'b', 'lastModified': 4},
        {'id': 'c', 'lastModified': 3},
      ]);
      expect(d.serverToLocalUpdates, [
        {'id': 'a', 'lastModified': 2},
      ]);
      expect(d.localToServerUpdates, [
        {'id': 'b', 'lastModified': 5},
      ]);
    });

    test('pulls server-only records and pushes local-only ones', () {
      final d = diffForSync([
        {'id': 'local', 'lastModified': 1},
      ], [
        {'id': 'server', 'lastModified': 1},
      ]);
      expect(d.serverToLocalUpdates, [
        {'id': 'server', 'lastModified': 1},
      ]);
      expect(d.localToServerUpdates, [
        {'id': 'local', 'lastModified': 1},
      ]);
    });

    test('matches records by a custom key', () {
      final d = diffForSync([
        {'key': 'gold', 'lastModified': 1},
      ], [
        {'key': 'gold', 'lastModified': 2},
      ], key: 'key');
      expect(d.serverToLocalUpdates, [
        {'key': 'gold', 'lastModified': 2},
      ]);
      expect(d.localToServerUpdates, isEmpty);
    });
  });

  group('relative dates', () {
    final now = DateTime(2026, 11, 16, 15);
    const vectors = {
      '1405/8/24': ['دیروز', 'دیروز 24 آبان', 'دیروز 1405/08/24'],
      '1405/8/25': ['امروز', 'امروز 25 آبان', 'امروز 1405/08/25'],
      '1405/8/26': ['فردا', 'فردا 26 آبان', 'فردا 1405/08/26'],
      '1405/8/27': ['چهارشنبه', 'چهارشنبه 27 آبان', 'چهارشنبه 1405/08/27'],
      '1404/7/14': ['دوشنبه', 'دوشنبه 14 مهر 1404', 'دوشنبه 1404/07/14'],
      '1406/1/1': ['یکشنبه', 'یکشنبه 1 فروردین 1406', 'یکشنبه 1406/01/01'],
    };

    test('getRelativeDayName / formatRelativeJalaaliDate / formatRelativeNumericDate', () {
      vectors.forEach((date, expected) {
        expect(getRelativeDayName(date, now: now), expected[0], reason: date);
        expect(formatRelativeJalaaliDate(date, now: now), expected[1], reason: date);
        expect(formatRelativeNumericDate(date, now: now), expected[2], reason: date);
      });
      expect(formatRelativeJalaaliDate(''), '');
    });

    test('jalaaliDateKey', () {
      expect(jalaaliDateKey('1403/5/7'), 14030507);
      expect(jalaaliDateKey('1403/05/07'), 14030507);
      expect(jalaaliDateKey(''), 0);
      expect(jalaaliDateKey('abc'), 0);
      expect(jalaaliDateKey('1403//7'), 14030007);
    });
  });
}
