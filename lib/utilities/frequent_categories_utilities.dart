// Port of utilities/frequent-categories.utilities.js.
// The most used categories per transaction type, offered as shortcuts on the
// add/edit transaction forms. Cached in localStorage so they show right away;
// the category store recalculates them from the transactions.
import 'dart:convert';
import 'dart:math' as math;

import '../modules/storage_manager/local_storage.dart';
import 'get_formatted_date.dart';
import 'js_array.dart';

const String frequentCategoriesKey = 'frequent-categories';
const int frequentCategoriesLimit = 5;

const List<String> _types = ['expense', 'income'];

// A use counts half as much every this many days, so the last month mostly
// decides, while older uses still rank the categories of a sparse history
const int _usageHalfLifeDays = 30;
const int _dayMs = 24 * 60 * 60 * 1000;

/// `{ expense: [...ids], income: [...ids] }`
typedef FrequentCategoryIds = Map<String, List<String>>;

FrequentCategoryIds _emptyFrequentCategoryIds() => {'expense': [], 'income': []};

FrequentCategoryIds readFrequentCategoryIds() {
  try {
    final raw = localStorage.getItem(frequentCategoriesKey);
    // JSON.parse(null) is null, and spreading null adds nothing
    final stored = raw == null ? null : jsonDecode(raw);
    final result = _emptyFrequentCategoryIds();
    if (stored is Map) {
      for (final entry in stored.entries) {
        result['${entry.key}'] = [for (final id in entry.value as List) '$id'];
      }
    }
    return result;
  } catch (_) {
    return _emptyFrequentCategoryIds();
  }
}

void writeFrequentCategoryIds(FrequentCategoryIds frequentCategoryIds) {
  try {
    localStorage.setItem(frequentCategoriesKey, jsonEncode(frequentCategoryIds));
  } catch (_) {
    // Storage unavailable: they're recalculated next time
  }
}

num _lastModified(Map<String, dynamic> transaction) {
  final value = transaction['lastModified'];
  return value is num ? value : 0;
}

// the transaction's own date, not when it was recorded or last edited
num _getUsedAt(Map<String, dynamic> transaction) {
  final date = transaction['date'];
  try {
    return (date is String && date.isNotEmpty)
        ? jalaaliDateToComparable(date)
        : _lastModified(transaction);
  } catch (_) {
    return _lastModified(transaction);
  }
}

class _Usage {
  double score = 0;
  num lastUsed = 0;
}

/// Scores each category by its uses, a recent use counting more than an old
/// one (see [_usageHalfLifeDays]), and keeps the top ones per type, the more
/// recently used first on a tie. A sub category is ranked on its own uses,
/// apart from its head category.
///
/// [transactions]: stored transactions, category as an id.
/// [categoryIds]: categories that can still be picked.
FrequentCategoryIds calculateFrequentCategoryIds(
  Iterable<Map<String, dynamic>> transactions,
  Set<String> categoryIds, {
  int? now,
}) {
  final nowMs = now ?? DateTime.now().millisecondsSinceEpoch;
  // insertion-ordered, like a JS Map
  final usage = <String, Map<String, _Usage>>{'expense': {}, 'income': {}};

  for (final transaction in transactions) {
    final type = transaction['type'];
    // stored as an id, but older or populated records may hold the object
    final rawCategory = transaction['category'];
    final category = rawCategory is Map ? rawCategory['id'] : rawCategory;
    if (transaction['isDeleted'] == true ||
        !_types.contains(type) ||
        category is! String ||
        !categoryIds.contains(category)) {
      continue;
    }

    final usedAt = _getUsedAt(transaction);
    // a future dated one counts as used today
    final ageInDays = math.max(0, nowMs - usedAt) / _dayMs;

    final used = usage[type]!.putIfAbsent(category, _Usage.new);
    used.score += math.pow(0.5, ageInDays / _usageHalfLifeDays);
    used.lastUsed = math.max(used.lastUsed, usedAt);
  }

  List<String> topIds(Map<String, _Usage> usageByCategory) {
    final sorted = jsSorted<MapEntry<String, _Usage>>(usageByCategory.entries, (a, b) {
      final byScore = b.value.score - a.value.score;
      if (byScore != 0) return byScore.sign.toInt();
      return (b.value.lastUsed - a.value.lastUsed).sign.toInt();
    });
    return [for (final e in sorted.take(frequentCategoriesLimit)) e.key];
  }

  return {'expense': topIds(usage['expense']!), 'income': topIds(usage['income']!)};
}
