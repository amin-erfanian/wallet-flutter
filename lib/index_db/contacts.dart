// Port of indexDB/contacts.js: the reads and writes are in simple_stores.dart
// (re-exported); this adds idbRepointContactReferences.
import '../modules/contact_redirects/contact_redirects.dart';
import 'database_provider.dart';

export 'simple_stores.dart' show idbGetContactById, idbGetContacts, idbUpdateContact, idbDeleteContact;

/// Moves the transactions, debts and checks that reference a replaced
/// contact (see modules/contact_redirects) to the contact that replaced it.
/// Their lastModified is bumped, so the next sync pushes them. Balances
/// aren't touched: the replacing contact took over the replaced one's
/// balance. Returns how many records were moved.
Future<int> idbRepointContactReferences() async {
  final contacts = await dbPromise.getAllRecords('contacts');
  final redirects = buildContactRedirects(contacts);
  if (redirects.isEmpty) return 0;

  var moved = 0;
  for (final (storeName, repoint) in [
    ('transactions', repointTransaction),
    ('debts', repointDebt),
    ('checks', repointCheck),
  ]) {
    // found in a read-only pass first
    final ids = [
      for (final record in await dbPromise.getAllRecords(storeName))
        if (repoint(record, redirects) != null) record['id'],
    ];
    if (ids.isEmpty) continue;

    await dbPromise.transaction(() async {
      for (final id in ids) {
        // read again: a record saved since must not go back to its old version
        final current = await dbPromise.getRecord(storeName, id);
        final updated = current == null ? null : repoint(current, redirects);
        if (updated == null) continue;
        await dbPromise.putRecord(storeName, updated);
        moved++;
      }
    });
  }
  return moved;
}

