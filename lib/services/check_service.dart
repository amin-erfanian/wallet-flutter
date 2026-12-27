// Port of services/check.service.js. SILENT: no error toast; the app works
// offline and these run in the background.
import '../libs/http.dart';

Future<dynamic> getChecks() => http.get('/checks', showErrorNotification: false);

Future<dynamic> insertManyChecksIntoServer(List<Map<String, dynamic>> checks) =>
    http.put('/checks', checks, showErrorNotification: false);
