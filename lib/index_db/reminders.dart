// Port of indexDB/reminders.js. Deleted reminders stay, marked isDeleted, so
// a later sync can tell the server about them.
import 'database_provider.dart';
import 'simple_stores.dart' show Rec;

Future<List<Rec>> idbGetReminders() => dbPromise.getAllRecords('reminders');

Future<void> idbPutReminders(List<Rec> reminders) async {
  if (reminders.isEmpty) return;
  await dbPromise.putRecords('reminders', reminders);
}
