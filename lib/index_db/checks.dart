// Port of indexDB/checks.js (same function names). A check is stored with
// its bank's key and its contacts' ids; a populated one has them as records.
import '../utilities/bank_logo_utilities.dart' show findBankByKey;
import 'database_provider.dart';
import 'simple_stores.dart' show Rec, idbGetContactById;

Future<Rec?> idbGetCheckById(String? checkId) => dbPromise.getRecord('checks', checkId);

Future<List<Rec>> idbGetChecks() => dbPromise.getAllRecords('checks');

Future<Rec> idbGetPopulatedCheck(Rec check) async {
  final contacts = await Future.wait([
    for (final id in (check['contacts'] as List? ?? const [])) idbGetContactById('$id'),
  ]);
  return {
    ...check,
    'bank': findBankByKey(check['bank']),
    'contacts': [for (final contact in contacts) ?contact],
  };
}

Future<List<Rec>> idbGetPopulatedChecks() async =>
    Future.wait((await idbGetChecks()).map(idbGetPopulatedCheck));

/// Adds the check only when its id isn't stored yet.
Future<void> idbStoreCheck(Rec check) => dbPromise.transaction(() async {
      final existing = await dbPromise.getRecord('checks', check['id']);
      if (existing == null) await dbPromise.putRecord('checks', check);
    });

Future<void> idbUpdateCheck(Rec check) => dbPromise.putRecord('checks', check);

Future<void> idbDeleteCheck(String checkId) => dbPromise.deleteRecord('checks', checkId);
