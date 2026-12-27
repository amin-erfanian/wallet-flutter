// Port of services/note.service.js. SILENT: no error toast; the app works
// offline and these run in the background.
import '../libs/http.dart';

Future<dynamic> getNotes() => http.get('/notes', showErrorNotification: false);

Future<dynamic> insertManyNotesIntoServer(List<Map<String, dynamic>> notes) =>
    http.put('/notes', notes, showErrorNotification: false);
