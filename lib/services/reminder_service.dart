// Port of services/reminder.service.js (SILENT calls).
import '../libs/http.dart';

Future<dynamic> getReminders() => http.get('/reminders', showErrorNotification: false);

Future<dynamic> insertManyRemindersIntoServer(List<Map<String, dynamic>> reminders) =>
    http.put('/reminders', reminders, showErrorNotification: false);
