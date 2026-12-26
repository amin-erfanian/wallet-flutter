// Port of services/debt.service.js (SILENT calls).
import '../libs/http.dart';

Future<dynamic> getDebts() => http.get('/debts', showErrorNotification: false);

Future<dynamic> insertManyDebtsIntoServer(List<Map<String, dynamic>> debts) =>
    http.put('/debts', debts, showErrorNotification: false);
