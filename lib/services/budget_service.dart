// Port of services/budget.service.js. Every call is SILENT (no error toast;
// the app works offline and these run in the background).
import '../libs/http.dart';

Future<dynamic> getBudgets() => http.get('/budgets', showErrorNotification: false);

Future<dynamic> insertManyBudgetsIntoServer(List<Map<String, dynamic>> budgets) =>
    http.put('/budgets', budgets, showErrorNotification: false);
