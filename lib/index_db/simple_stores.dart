// Ports of the plain IndexedDB helper files (same function names):
// resources.js, categories.js, contacts.js, debts.js, loans.js, notes.js,
// currency.js, assets-value.js, custom-assets-value.js, draft-transactions.js,
// processed-sms.js. Records are Maps exactly like the JS objects.
import 'database_provider.dart';

typedef Rec = Map<String, dynamic>;

// ---------- index-db.js ----------
/// Writes all the records in one transaction (much faster than one per record
/// when a sync brings thousands of them).
Future<void> idbPutMany(String storeName, List<Rec> records) async {
  if (records.isEmpty) return;
  await dbPromise.putRecords(storeName, records);
}

// ---------- resources.js ----------
Future<Rec?> idbGetResourceById(String? resourceId) => dbPromise.getRecord('resources', resourceId);
Future<List<Rec>> idbGetResources() => dbPromise.getAllRecords('resources');
/// Adds the wallet only when its id isn't stored yet (like resources.js).
Future<Rec> idbStoreResource(Rec resource) async {
  await dbPromise.transaction(() async {
    final existing = await dbPromise.getRecord('resources', resource['id']);
    if (existing == null) await dbPromise.putRecord('resources', resource);
  });
  return resource;
}
Future<Rec> idbUpdateResource(Rec resource) async {
  await dbPromise.putRecord('resources', resource);
  return resource;
}
Future<void> idbDeleteResource(String resourceId) => dbPromise.deleteRecord('resources', resourceId);

// ---------- categories.js ----------
Future<Rec?> idbGetCategoryById(String? categoryId) => dbPromise.getRecord('categories', categoryId);
Future<List<Rec>> idbGetCategories() => dbPromise.getAllRecords('categories');
Future<Rec> idbStoreCategory(Rec category) async {
  await dbPromise.putRecord('categories', category);
  return category;
}
Future<Rec> idbUpdateCategory(Rec category) async {
  await dbPromise.putRecord('categories', category);
  return category;
}
Future<void> idbUpdateCategories(List<Rec> categories) async {
  if (categories.isEmpty) return;
  await dbPromise.putRecords('categories', categories);
}

// ---------- transactions.js (only what is ported so far; Phase 5 moves it to its own file) ----------
Future<List<Rec>> idbGetTransactions() => dbPromise.getAllRecords('transactions');
Future<void> idbDeleteCategory(String categoryId) => dbPromise.deleteRecord('categories', categoryId);

// ---------- contacts.js ----------
Future<Rec?> idbGetContactById(String? contactId) => dbPromise.getRecord('contacts', contactId);
Future<List<Rec>> idbGetContacts() => dbPromise.getAllRecords('contacts');
Future<Rec> idbStoreContact(Rec contact) async {
  await dbPromise.putRecord('contacts', contact);
  return contact;
}
Future<Rec> idbUpdateContact(Rec contact) async {
  await dbPromise.putRecord('contacts', contact);
  return contact;
}
Future<void> idbDeleteContact(String contactId) => dbPromise.deleteRecord('contacts', contactId);

// ---------- debts.js ----------
Future<Rec?> idbGetDebtById(String? debtId) => dbPromise.getRecord('debts', debtId);
Future<List<Rec>> idbGetDebts() => dbPromise.getAllRecords('debts');
Future<Rec> idbStoreDebt(Rec debt) async {
  await dbPromise.putRecord('debts', debt);
  return debt;
}
Future<Rec> idbUpdateDebt(Rec debt) async {
  await dbPromise.putRecord('debts', debt);
  return debt;
}
Future<void> idbDeleteDebt(String debtId) => dbPromise.deleteRecord('debts', debtId);

// ---------- loans.js ----------
Future<Rec?> idbGetLoanById(String? loanId) => dbPromise.getRecord('loans', loanId);
Future<List<Rec>> idbGetLoans() => dbPromise.getAllRecords('loans');
Future<Rec> idbStoreLoan(Rec loan) async {
  await dbPromise.putRecord('loans', loan);
  return loan;
}
Future<Rec> idbUpdateLoan(Rec loan) async {
  await dbPromise.putRecord('loans', loan);
  return loan;
}
Future<void> idbDeleteLoan(String loanId) => dbPromise.deleteRecord('loans', loanId);

// ---------- notes.js ----------
Future<Rec?> idbGetNoteById(String? noteId) => dbPromise.getRecord('notes', noteId);
Future<List<Rec>> idbGetNotes() => dbPromise.getAllRecords('notes');
Future<Rec> idbStoreNote(Rec note) async {
  await dbPromise.putRecord('notes', note);
  return note;
}
Future<Rec> idbUpdateNote(Rec note) async {
  await dbPromise.putRecord('notes', note);
  return note;
}
Future<void> idbDeleteNote(String noteId) => dbPromise.deleteRecord('notes', noteId);

// ---------- currency.js ----------
Future<Rec?> idbGetCurrencyByKey(String? currencyKey) => dbPromise.getRecord('currency', currencyKey);
Future<Rec?> idbGetCurrencyByName(String? currencyName) => dbPromise.getRecord('currency', currencyName);
Future<List<Rec>> idbGetCurrenciesList() => dbPromise.getAllRecords('currency');
Future<void> idbPutCurrency(Rec currency) => dbPromise.putRecord('currency', currency);

// ---------- assets-value.js ----------
Future<Rec?> idbGetAssetValueByKey(String? assetKey) => dbPromise.getRecord('assets-value', assetKey);
Future<List<Rec>> idbGetAssetsValueList() => dbPromise.getAllRecords('assets-value');
Future<void> idbPutAssetValue(Rec assetValue) => dbPromise.putRecord('assets-value', assetValue);

// ---------- custom-assets-value.js ----------
Future<Rec?> idbGetCustomAssetValueByKey(String? key) => dbPromise.getRecord('custom-assets-value', key);
Future<List<Rec>> idbGetCustomAssetsValueList() => dbPromise.getAllRecords('custom-assets-value');
Future<void> idbPutCustomAssetValue(Rec value) => dbPromise.putRecord('custom-assets-value', value);

// ---------- draft-transactions.js ----------
Future<List<Rec>> idbGetDraftTransactions() => dbPromise.getAllRecords('draft-transactions');
Future<Rec?> idbGetDraftTransactionById(String? id) => dbPromise.getRecord('draft-transactions', id);
Future<Rec> idbStoreDraftTransaction(Rec draftTransaction) async {
  if (draftTransaction['id'] == null) {
    throw StateError('Draft transaction requires an id before persisting.');
  }
  await dbPromise.putRecord('draft-transactions', draftTransaction);
  return draftTransaction;
}
Future<void> idbDeleteDraftTransaction(String? id) async {
  if (id == null) return;
  await dbPromise.deleteRecord('draft-transactions', id);
}
Future<void> idbClearDraftTransactions() => dbPromise.clearStore('draft-transactions');

// ---------- processed-sms.js ----------
const latestProcessedMarkerHash = '__latest_processed_timestamp__';

Future<void> idbMarkSmsProcessed({required String? hash, int? timestamp}) async {
  if (hash == null || hash.isEmpty) return;
  await dbPromise.putRecord('processed-sms', {
    'hash': hash,
    'timestamp': timestamp ?? DateTime.now().millisecondsSinceEpoch,
  });
}

Future<void> idbUnmarkSmsProcessed(String? hash) async {
  if (hash == null || hash.isEmpty) return;
  await dbPromise.deleteRecord('processed-sms', hash);
}

Future<bool> idbHasProcessedSms(String? hash) async {
  if (hash == null || hash.isEmpty) return false;
  return (await dbPromise.getRecord('processed-sms', hash)) != null;
}

Future<int?> idbGetLatestProcessedTimestamp() async {
  final rows = await dbPromise
      .customSelect('SELECT "timestamp" FROM "processed_sms" ORDER BY "timestamp" DESC LIMIT 1')
      .get();
  if (rows.isEmpty) return null;
  return rows.first.data['timestamp'] as int?;
}

Future<void> idbPruneProcessedSms(int? olderThan) async {
  if (olderThan == null) return;
  await dbPromise.customStatement(
    'DELETE FROM "processed_sms" WHERE "timestamp" IS NOT NULL AND "timestamp" < ?',
    [olderThan],
  );
}

/// Used when SMS reading is enabled for a resource, so older messages are skipped.
Future<void> idbSetLatestProcessedTimestamp([int? timestamp]) => dbPromise.putRecord('processed-sms', {
      'hash': latestProcessedMarkerHash,
      'timestamp': timestamp ?? DateTime.now().millisecondsSinceEpoch,
    });
