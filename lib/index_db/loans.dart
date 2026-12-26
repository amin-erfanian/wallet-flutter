// Port of indexDB/loans.js (same function names).
import 'database_provider.dart';
import 'simple_stores.dart' show Rec;

Future<Rec?> idbGetLoanById(String? loanId) => dbPromise.getRecord('loans', loanId);

Future<List<Rec>> idbGetLoans() => dbPromise.getAllRecords('loans');

/// Adds the loan only when its id isn't stored yet.
Future<void> idbStoreLoan(Rec loan) => dbPromise.transaction(() async {
      final existing = await dbPromise.getRecord('loans', loan['id']);
      if (existing == null) await dbPromise.putRecord('loans', loan);
    });

Future<void> idbUpdateLoan(Rec loan) => dbPromise.putRecord('loans', loan);

Future<void> idbDeleteLoan(String loanId) => dbPromise.deleteRecord('loans', loanId);
