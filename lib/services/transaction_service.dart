// Port of services/transaction.service.js. Every call is SILENT (no error
// toast; the app works offline and these run in the background).
import '../libs/http.dart';

Future<dynamic> getTransactionList() => http.get('/transactions', showErrorNotification: false);

Future<dynamic> addTransaction(Map<String, dynamic> transaction) =>
    http.post('/transactions', transaction, showErrorNotification: false);

Future<dynamic> insertManyTransactionsIntoServer(List<Map<String, dynamic>> transactions) =>
    http.put('/transactions', transactions, showErrorNotification: false);

Future<dynamic> deleteManyTransactionsFromServer(List<Map<String, dynamic>> transactions) =>
    http.put('/transactions/delete', transactions, showErrorNotification: false);

Future<dynamic> editTransaction(Map<String, dynamic> transaction) =>
    http.put('/transactions/${transaction['id']}', transaction, showErrorNotification: false);

Future<dynamic> deleteTransaction(String transactionId) =>
    http.delete('/transactions/$transactionId', showErrorNotification: false);
