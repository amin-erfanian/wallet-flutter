// Port of utilities/goal-timeline.utilities.js.
import 'data_convertor_utilities.dart' show assetSizeDecimals;
import 'get_formatted_date.dart' show jalaaliDateKey;
import 'js_array.dart';
import 'js_values.dart';
import 'rec.dart';

/// What one source of a goal held on a day; [value] in the goal's currency.
typedef GoalTimelineShare = ({String key, String sourceType, String source, num amount, num value});

/// What a goal held at the end of a day with entries; shares: the largest
/// value first.
typedef GoalTimelinePoint = ({String date, num total, bool isReached, List<GoalTimelineShare> shares});

class _Held {
  _Held(this.key, this.sourceType, this.source);

  final String key;
  final String sourceType;
  final String source;
  num amount = 0;
  num? price;
}

// float math leaves noise in sums (0.1 + 0.2)
num _round(num value) => jsNum(double.parse(value.toStringAsFixed(assetSizeDecimals)));

num _numOr0(Object? v) {
  final n = jsNumber(v);
  return n.isNaN ? 0 : n;
}

int _byTime(Rec a, Rec b) {
  final diff = jalaaliDateKey(a['date']) - jalaaliDateKey(b['date']);
  return diff != 0 ? diff : '${a['createdAt'] ?? ''}'.compareTo('${b['createdAt'] ?? ''}');
}

/// What one unit was worth when the entry was recorded, or null.
num? _recordedPrice(Rec entry) {
  final price = _numOr0(entry['valueAtTime']) / _numOr0(entry['amount']);
  return price.isFinite && price > 0 ? price : null;
}

/// What a goal held at the end of each day that has entries, oldest first.
/// Old prices aren't stored, so a source keeps the price of its last entry
/// until the next one.
///
/// The entries that released a reached goal's money don't empty it here: they
/// end the line at what it held, on a point marked isReached.
///
/// [entries]: the goal's existing entries, in any order. [priceToday]: what
/// one unit of a source is worth in the goal's currency; isFixed when that
/// never changes (the same currency). [today] ends the line of a goal that
/// isn't reached on this day, at today's prices.
List<GoalTimelinePoint> getGoalTimeline(
  Iterable<Rec> entries,
  ({num? price, bool isFixed}) Function(String sourceType, String source) priceToday, {
  String? today,
}) {
  final sources = <String, _Held>{};
  final points = <GoalTimelinePoint>[];

  _Held heldOf(Rec entry) {
    final sourceType = '${entry['sourceType']}', source = '${entry['source']}';
    final key = '$sourceType:$source';
    return sources.putIfAbsent(key, () => _Held(key, sourceType, source));
  }

  void setPrice(_Held held, Rec entry) {
    final today = priceToday(held.sourceType, held.source);
    held.price = today.isFixed ? today.price : _recordedPrice(entry) ?? held.price ?? today.price ?? 0;
  }

  // several entries of one day are one point
  void savePoint(String date, bool isReached) {
    final shares = jsSorted<GoalTimelineShare>([
      for (final held in sources.values)
        if (held.amount > 0)
          (
            key: held.key,
            sourceType: held.sourceType,
            source: held.source,
            amount: held.amount,
            value: held.amount * (held.price ?? 0),
          ),
    ], (a, b) => (b.value - a.value).sign.toInt());
    final point = (
      date: date,
      total: shares.fold<num>(0, (sum, share) => sum + share.value),
      isReached: isReached,
      shares: shares,
    );
    if (points.isNotEmpty && jalaaliDateKey(points.last.date) == jalaaliDateKey(date)) {
      points.last = point;
    } else {
      points.add(point);
    }
  }

  final sorted = jsSorted<Rec>(entries, _byTime);

  for (final entry in sorted) {
    if (entry['isRelease'] == true) continue;
    final held = heldOf(entry);
    held.amount = _round(held.amount + (entry['type'] == 'unset' ? -1 : 1) * _numOr0(entry['amount']));
    setPrice(held, entry);
    savePoint('${entry['date']}', false);
  }

  final releases = [for (final entry in sorted) if (entry['isRelease'] == true) entry];
  if (releases.isNotEmpty) {
    for (final entry in releases) {
      setPrice(heldOf(entry), entry);
    }
    // an entry can have a date after the day the goal was reached
    var date = '${releases.last['date']}';
    if (points.isNotEmpty && jalaaliDateKey(points.last.date) >= jalaaliDateKey(date)) date = points.last.date;
    savePoint(date, true);
  } else if (today != null && points.isNotEmpty && jalaaliDateKey(points.last.date) < jalaaliDateKey(today)) {
    for (final held in sources.values) {
      held.price = priceToday(held.sourceType, held.source).price ?? held.price;
    }
    savePoint(today, false);
  }

  return points;
}
