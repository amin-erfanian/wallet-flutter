// Port of services/goal.service.js. Every call is SILENT (no error toast;
// the app works offline and these run in the background).
import '../libs/http.dart';

Future<dynamic> getGoals() => http.get('/goals', showErrorNotification: false);

Future<dynamic> insertManyGoalsIntoServer(List<Map<String, dynamic>> goals) =>
    http.put('/goals', goals, showErrorNotification: false);

Future<dynamic> getGoalEntries() => http.get('/goal-entries', showErrorNotification: false);

Future<dynamic> insertManyGoalEntriesIntoServer(List<Map<String, dynamic>> entries) =>
    http.put('/goal-entries', entries, showErrorNotification: false);
