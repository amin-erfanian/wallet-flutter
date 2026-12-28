// The same cases as the client's test/goal-timeline.test.js.
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/utilities/goal_timeline_utilities.dart';

// wallets hold the goal's own currency; an asset is worth 30 today
({num? price, bool isFixed}) _priceToday(String sourceType, String source) =>
    sourceType == 'asset' ? (price: 30, isFixed: false) : (price: 1, isFixed: true);

Map<String, dynamic> _entry(String date, num amount, [Map<String, dynamic> fields = const {}]) => {
      'type': 'set',
      'sourceType': 'resource',
      'source': 'a',
      'date': date,
      'amount': amount,
      'valueAtTime': amount,
      'createdAt': date,
      ...fields,
    };

List<(String, num)> _totals(List<Map<String, dynamic>> entries) =>
    [for (final p in getGoalTimeline(entries, _priceToday)) (p.date, p.total)];

void main() {
  test('one point a day, oldest first, whatever the order of the entries', () {
    expect(
      _totals([
        _entry('1405/10/2', 50),
        _entry('1405/2/10', 100),
        _entry('1405/2/10', 20, {'type': 'unset'}),
      ]),
      [('1405/2/10', 80), ('1405/10/2', 130)],
    );
    expect(_totals([]), isEmpty);
  });

  test("an asset keeps the price of its last entry; without one, today's", () {
    const gold = {'sourceType': 'asset', 'source': 'g'};
    final points = getGoalTimeline([
      _entry('1405/1/1', 2, {...gold, 'valueAtTime': 20}),
      _entry('1405/1/2', 5),
      _entry('1405/1/3', 1, {...gold, 'valueAtTime': 15}),
    ], _priceToday);
    expect(points.map((p) => p.total), [20, 25, 50]);
    expect(points[2].shares.map((s) => (s.key, s.value)), [('asset:g', 45), ('resource:a', 5)]);
    expect(_totals([_entry('1405/1/1', 2, {...gold, 'valueAtTime': null})]), [('1405/1/1', 60)]);
  });

  test("a source of the goal's own currency ignores the recorded value", () {
    expect(_totals([_entry('1405/1/1', 100, {'valueAtTime': 1000})]), [('1405/1/1', 100)]);
  });

  test('a source taken back whole is no share anymore', () {
    final points =
        getGoalTimeline([_entry('1405/1/1', 100), _entry('1405/1/2', 100, {'type': 'unset'})], _priceToday);
    expect(points[1].total, 0);
    expect(points[1].shares, isEmpty);
  });

  test("an active goal's line goes on to today, at today's prices", () {
    const today = '1405/2/1';
    const gold = {'sourceType': 'asset', 'source': 'g', 'valueAtTime': 20};
    List<(String, num)> totals(List<Map<String, dynamic>> entries) =>
        [for (final p in getGoalTimeline(entries, _priceToday, today: today)) (p.date, p.total)];
    expect(totals([_entry('1405/1/1', 2, gold), _entry('1405/1/1', 5)]), [('1405/1/1', 25), (today, 65)]);
    // nothing to add: an entry today, no entries, or a reached goal
    expect(totals([_entry(today, 5)]), [(today, 5)]);
    expect(totals([]), isEmpty);
    expect(
      totals([_entry('1405/1/1', 5), _entry('1405/1/2', 5, {'type': 'unset', 'isRelease': true})]),
      [('1405/1/1', 5), ('1405/1/2', 5)],
    );
  });

  test('reaching the goal ends the line at what it held', () {
    const release = {'type': 'unset', 'isRelease': true};
    final points = getGoalTimeline([_entry('1405/1/1', 100), _entry('1405/1/5', 100, release)], _priceToday);
    expect(points.map((p) => (p.date, p.total, p.isReached)), [('1405/1/1', 100, false), ('1405/1/5', 100, true)]);
    // reached before the date of its last entry
    expect(
      getGoalTimeline([_entry('1405/1/9', 100), _entry('1405/1/5', 100, release)], _priceToday)
          .map((p) => (p.date, p.isReached)),
      [('1405/1/9', true)],
    );
  });
}
