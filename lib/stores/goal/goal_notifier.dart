// Port of stores/goal/actions.js (Pinia store `goal`, client 1.25.2).
// Same action names, toasts and thrown errors. Goals and their entries are
// kept when deleted (marked isDeleted) so the deletion syncs.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/goal_sort.dart';
import '../../index_db/goals.dart';
import '../../index_db/simple_stores.dart' show idbPutMany;
import '../../libs/object_id.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/goal_schema.dart';
import '../../services/goal_service.dart' as goal_service;
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/goal_utilities.dart' show goalEntryUnset;
import '../../utilities/jalaali_calculations.dart' show getCurrentJalaaliDateTime;
import '../../utilities/js_values.dart';
import '../user/user_notifier.dart';
import 'goal_state.dart';

export 'goal_state.dart';

final goalProvider = NotifierProvider<GoalNotifier, GoalState>(GoalNotifier.new);

// a goal (with its arrays) is cloned before it's stored, like the JS
// JSON round trip of a reactive object
Rec _toPlainGoal(Rec goal) => Map<String, dynamic>.from(jsonDecode(jsonEncode(goal)) as Map);

// Number(removeCommas(String(value)))
num _typedNumber(Object? value) => jsNum(jsNumber(removeCommas('$value')));

Future<void> _saveGoal(Rec goal) async {
  try {
    validateGoal(goal);
  } on SchemaValidationError catch (error) {
    toast.error(error.message);
    rethrow;
  }
  await idbPutGoal(goal);
}

Future<void> _saveGoalEntry(Rec entry) async {
  try {
    validateGoalEntry(entry);
  } on SchemaValidationError catch (error) {
    toast.error(error.message);
    rethrow;
  }
  await idbPutGoalEntry(entry);
}

List<Rec> _asRecs(Object? res) => [for (final r in res as List) Map<String, dynamic>.from(r as Map)];

class GoalNotifier extends Notifier<GoalState> {
  @override
  GoalState build() => GoalState(sortMode: readStoredGoalSortMode());

  /// null when the server couldn't be reached, so the sync skips goals
  Future<List<Rec>?> getServerGoals() async {
    try {
      final res = await goal_service.getGoals();
      return res is List ? _asRecs(res) : null;
    } catch (error) {
      debugPrint('Failed to fetch goals from server: $error');
      return null;
    }
  }

  Future<dynamic> insertManyGoalsIntoServer(List<Rec> goals) async {
    try {
      return await goal_service.insertManyGoalsIntoServer(goals);
    } catch (error) {
      debugPrint('Failed to send goals to server: $error');
    }
  }

  /// null when the server couldn't be reached, so the sync skips them
  Future<List<Rec>?> getServerGoalEntries() async {
    try {
      final res = await goal_service.getGoalEntries();
      return res is List ? _asRecs(res) : null;
    } catch (error) {
      debugPrint('Failed to fetch goal entries from server: $error');
      return null;
    }
  }

  Future<dynamic> insertManyGoalEntriesIntoServer(List<Rec> entries) async {
    try {
      return await goal_service.insertManyGoalEntriesIntoServer(entries);
    } catch (error) {
      debugPrint('Failed to send goal entries to server: $error');
    }
  }

  Future<void> loadGoalEntries() async {
    try {
      state = state.copyWith(goalEntries: await idbGetGoalEntries());
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch goal entries from indexDB'});
      debugPrint('Failed to fetch goal entries from indexDB: $error');
    }
  }

  Future<void> loadGoals() async {
    try {
      state = state.copyWith(goals: await idbGetGoals());
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch goals from indexDB'});
      debugPrint('Failed to fetch goals from indexDB: $error');
    }
  }

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(GOAL_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  /// After every goal's index, so a new goal goes last among the same date.
  int nextGoalIndex() {
    num max = -1;
    for (final goal in state.goals) {
      final index = jsNumber(goal['index'] ?? 0);
      if (index > max) max = index;
    }
    return max.toInt() + 1;
  }

  /// [goal]: title, targetAmount (may have thousands commas), currency, date,
  /// icon, color.
  Future<Rec> createGoal(Rec goal) async {
    final userId = ref.read(userProvider).get<String>('id');
    final validGoal = <String, dynamic>{
      ...goal,
      'title': '${goal['title']}'.trim(),
      'targetAmount': _typedNumber(goal['targetAmount']),
      'savedAmount': 0,
      'id': ObjectId().toHexString(),
      'user': userId,
      'index': nextGoalIndex(),
      'isReached': false,
      'createdAt': jsIsoString(),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isDeleted': false,
    };

    await _saveGoal(validGoal);
    state = state.copyWith(goals: [...state.goals, validGoal]);
    return validGoal;
  }

  /// [goal]: the stored goal with the edited fields; targetAmount may have
  /// thousands commas.
  Future<Rec> editGoal(Rec goal) async {
    final validGoal = <String, dynamic>{
      ..._toPlainGoal(goal),
      'title': '${goal['title']}'.trim(),
      'targetAmount': _typedNumber(goal['targetAmount']),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    };

    await _saveGoal(validGoal);
    state = state.copyWith(goals: [
      for (final saved in state.goals) saved['id'] == validGoal['id'] ? validGoal : saved,
    ]);
    return validGoal;
  }

  /// The goal's currency changed: what its entries were worth when they were
  /// recorded moves to the new one, at today's rate. [rate]: what one of the
  /// old currency is in the new one.
  Future<void> convertGoalEntryValues(Object? goalId, num rate) async {
    if (!(rate > 0) || rate == 1) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final convertedById = {
      for (final entry in state.goalEntries)
        if (entry['goal'] == goalId && entry['isDeleted'] != true && entry['valueAtTime'] is num)
          entry['id']: <String, dynamic>{
            ..._toPlainGoal(entry),
            'valueAtTime': (entry['valueAtTime'] as num) * rate,
            'lastModified': now,
          },
    };
    if (convertedById.isEmpty) return;

    await idbPutMany('goalEntries', [...convertedById.values]);
    state = state.copyWith(goalEntries: [for (final saved in state.goalEntries) convertedById[saved['id']] ?? saved]);
  }

  /// Marks the goal as reached and releases all it holds: an unset entry for
  /// each source, so the history ends with them. The entries go first: if the
  /// goal then fails to save, trying again finds nothing left to release.
  /// [sources]: what the goal holds (GoalSavings.goalSources).
  Future<Rec> markGoalReached(
    Rec goal,
    List<({String sourceType, String source, num amount, num? value})> sources,
  ) async {
    final now = DateTime.now();
    final releases = <Rec>[
      for (final held in sources)
        {
          'goal': goal['id'],
          'type': goalEntryUnset,
          'sourceType': held.sourceType,
          'source': held.source,
          'amount': held.amount,
          'valueAtTime': held.value == null ? null : jsRound(held.value!),
          'note': '',
          'date': getCurrentJalaaliDateTime(now: now),
          'isRelease': true,
          'id': ObjectId().toHexString(),
          'createdAt': jsIsoString(now),
          'lastModified': now.millisecondsSinceEpoch,
          'isDeleted': false,
        },
    ];
    if (releases.isNotEmpty) {
      await idbPutMany('goalEntries', releases);
      state = state.copyWith(goalEntries: [...state.goalEntries, ...releases]);
    }
    return editGoal({...goal, 'isReached': true});
  }

  /// Puts a reached goal back among the active ones: without its release
  /// entries (kept, marked deleted, to sync) it holds what it held before.
  Future<Rec> unmarkGoalReached(Rec goal) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final removedById = {
      for (final entry in state.goalEntries)
        if (entry['goal'] == goal['id'] && entry['isRelease'] == true && entry['isDeleted'] != true)
          entry['id']: <String, dynamic>{..._toPlainGoal(entry), 'isDeleted': true, 'lastModified': now},
    };
    if (removedById.isNotEmpty) {
      await idbPutMany('goalEntries', [...removedById.values]);
      state = state.copyWith(goalEntries: [for (final saved in state.goalEntries) removedById[saved['id']] ?? saved]);
    }
    return editGoal({...goal, 'isReached': false});
  }

  /// Saves the user's custom order: each goal's index becomes its place in
  /// [orderedGoals]. Only the goals that moved get a new lastModified, so
  /// just they sync.
  Future<void> reorderGoals(List<Rec> orderedGoals) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final movedGoals = <Rec>[
      for (var index = 0; index < orderedGoals.length; index++)
        if (orderedGoals[index]['index'] != index)
          {..._toPlainGoal(orderedGoals[index]), 'index': index, 'lastModified': now},
    ];
    if (movedGoals.isEmpty) return;

    await idbPutMany('goals', movedGoals);
    final movedById = {for (final goal in movedGoals) goal['id']: goal};
    state = state.copyWith(goals: [for (final saved in state.goals) movedById[saved['id']] ?? saved]);
  }

  /// kept, marked deleted, so the deletion syncs to the server; its entries
  /// go with it, so nothing stays set aside for a goal that's gone
  Future<void> deleteGoal(Rec goal) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final deletedGoal = {..._toPlainGoal(goal), 'isDeleted': true, 'lastModified': now};
    final deletedEntries = [
      for (final entry in state.goalEntries)
        if (entry['goal'] == goal['id'] && entry['isDeleted'] != true)
          {..._toPlainGoal(entry), 'isDeleted': true, 'lastModified': now},
    ];

    await idbPutGoal(deletedGoal);
    await idbPutMany('goalEntries', deletedEntries);
    final deletedById = {for (final entry in deletedEntries) entry['id']: entry};
    state = state.copyWith(
      goals: [for (final saved in state.goals) saved['id'] == deletedGoal['id'] ? deletedGoal : saved],
      goalEntries: [for (final saved in state.goalEntries) deletedById[saved['id']] ?? saved],
    );
  }

  /// Sets aside part of a wallet or an asset for a goal (type 'set'), or
  /// takes it back ('unset'). Nothing moves: this only records it.
  /// [entry]: goal, type, sourceType ('resource' | 'asset'), source, amount
  /// (in the source's unit, may have thousands commas), valueAtTime, note,
  /// date.
  Future<Rec> createGoalEntry(Rec entry) async {
    final now = DateTime.now();
    final validEntry = <String, dynamic>{
      ...entry,
      'amount': _typedNumber(entry['amount']),
      'note': '${entry['note'] ?? ''}'.trim(),
      'id': ObjectId().toHexString(),
      'createdAt': jsIsoString(now),
      'lastModified': now.millisecondsSinceEpoch,
      'isDeleted': false,
    };

    await _saveGoalEntry(validEntry);
    state = state.copyWith(goalEntries: [...state.goalEntries, validEntry]);
    return validEntry;
  }

  /// [entry]: the stored entry with the edited fields.
  Future<Rec> editGoalEntry(Rec entry) async {
    final validEntry = <String, dynamic>{
      ..._toPlainGoal(entry),
      'amount': _typedNumber(entry['amount']),
      'note': '${entry['note'] ?? ''}'.trim(),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    };

    await _saveGoalEntry(validEntry);
    state = state.copyWith(goalEntries: [
      for (final saved in state.goalEntries) saved['id'] == validEntry['id'] ? validEntry : saved,
    ]);
    return validEntry;
  }

  /// kept, marked deleted, so the deletion syncs to the server
  Future<void> deleteGoalEntry(Rec entry) async {
    final deletedEntry = {..._toPlainGoal(entry), 'isDeleted': true, 'lastModified': DateTime.now().millisecondsSinceEpoch};

    await idbPutGoalEntry(deletedEntry);
    state = state.copyWith(goalEntries: [
      for (final saved in state.goalEntries) saved['id'] == deletedEntry['id'] ? deletedEntry : saved,
    ]);
  }
}
