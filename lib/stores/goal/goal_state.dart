// Port of stores/goal/state.js + getters.js (client 1.25.2).
import '../../constants/goal_sort.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../modules/storage_manager/local_storage.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';

export '../../index_db/simple_stores.dart' show Rec;

/// How the goals page orders goals. A per-device preference, not synced.
String readStoredGoalSortMode() {
  final stored = localStorage.getItem(GOAL_SORT_MODE_KEY);
  return GOAL_SORT_MODES.values.contains(stored) ? stored! : GOAL_SORT_MODES['DATE']!;
}

// the user's custom order (index), then the oldest goal first; a new goal
// gets the next index, so it goes last
int _byIndex(Rec a, Rec b) {
  final diff = jsNumber(a['index'] ?? 0) - jsNumber(b['index'] ?? 0);
  if (diff != 0 && !diff.isNaN) return diff.sign.toInt();
  return '${a['createdAt'] ?? ''}'.compareTo('${b['createdAt'] ?? ''}');
}

/// jalaaliDateToComparable, or null where JS would get NaN (a missing or
/// malformed date), so the comparison falls through like `NaN || next`.
int? goalDateComparable(Object? date) {
  try {
    return jalaaliDateToComparable('$date');
  } catch (_) {
    return null;
  }
}

// the nearest target date first, then the custom order
int _byDate(Rec a, Rec b) {
  final da = goalDateComparable(a['date']), db = goalDateComparable(b['date']);
  if (da != null && db != null && da != db) return (da - db).sign;
  return _byIndex(a, b);
}

class GoalState {
  const GoalState({this.goals = const [], this.goalEntries = const [], this.sortMode = 'date'});

  /// every goal in IndexedDB, deleted ones included (they're kept to sync)
  final List<Rec> goals;

  /// every goal entry (set / unset) of every goal, deleted ones included
  final List<Rec> goalEntries;

  /// GOAL_SORT_MODES value.
  final String sortMode;

  GoalState copyWith({List<Rec>? goals, List<Rec>? goalEntries, String? sortMode}) => GoalState(
        goals: goals ?? this.goals,
        goalEntries: goalEntries ?? this.goalEntries,
        sortMode: sortMode ?? this.sortMode,
      );

  // ---------- getters (getters.js) ----------

  /// every existing goal, in the goals page's chosen order
  List<Rec> get activeGoals => jsSorted(
        goals.where((goal) => goal['isDeleted'] != true),
        sortMode == GOAL_SORT_MODES['CUSTOM'] ? _byIndex : _byDate,
      );

  /// the ones the user hasn't marked as reached; goals saved before the flag
  /// existed don't have it
  List<Rec> get unreachedGoals => [for (final goal in activeGoals) if (goal['isReached'] != true) goal];

  /// the ones marked as reached, in the same order
  List<Rec> get reachedGoals => [for (final goal in activeGoals) if (goal['isReached'] == true) goal];

  /// an existing goal by id, or null
  Rec? goalById(Object? id) {
    for (final goal in goals) {
      if (goal['id'] == id && goal['isDeleted'] != true) return goal;
    }
    return null;
  }

  /// every existing entry, of goals that exist
  List<Rec> get activeGoalEntries {
    final goalIds = {for (final goal in goals) if (goal['isDeleted'] != true) goal['id']};
    return [
      for (final entry in goalEntries)
        if (entry['isDeleted'] != true && goalIds.contains(entry['goal'])) entry,
    ];
  }

  /// a goal's existing entries
  List<Rec> entriesOfGoal(Object? goalId) => [
        for (final entry in activeGoalEntries)
          if (entry['goal'] == goalId) entry,
      ];
}
