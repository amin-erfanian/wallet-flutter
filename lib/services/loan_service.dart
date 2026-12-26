// Port of services/loan.service.js. Every call is SILENT (no error toast;
// the app works offline and these run in the background).
import '../libs/http.dart';

Future<dynamic> getLoans() => http.get('/loans', showErrorNotification: false);

Future<dynamic> insertManyLoansIntoServer(List<Map<String, dynamic>> loans) =>
    http.put('/loans', loans, showErrorNotification: false);

Future<dynamic> addLoan(Map<String, dynamic> loan) => http.post('/loans', loan, showErrorNotification: false);

Future<dynamic> editLoan(Map<String, dynamic> loan) =>
    http.put('/loans/${loan['id']}', loan, showErrorNotification: false);

Future<dynamic> deleteLoan(String loanId) => http.delete('/loans/$loanId', showErrorNotification: false);
