// Ports of indexDB/goals.js and indexDB/goal-entries.js (same function names).
import 'database_provider.dart';
import 'simple_stores.dart' show Rec;

// ---------- goals.js ----------
Future<List<Rec>> idbGetGoals() => dbPromise.getAllRecords('goals');

// adds or replaces the goal (a deleted one is kept, marked isDeleted, so
// the deletion syncs)
Future<void> idbPutGoal(Rec goal) => dbPromise.putRecord('goals', goal);

// ---------- goal-entries.js ----------
Future<List<Rec>> idbGetGoalEntries() => dbPromise.getAllRecords('goalEntries');

// adds or replaces the entry (a deleted one is kept, marked isDeleted, so
// the deletion syncs)
Future<void> idbPutGoalEntry(Rec entry) => dbPromise.putRecord('goalEntries', entry);
