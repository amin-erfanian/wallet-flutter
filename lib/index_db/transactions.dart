// Port of indexDB/transactions.js (client 1.24.7): populated transactions,
// the balance-moving save (idbSaveTransactionWithBalances), and the wallet /
// contact balance rebuilds. Records are Maps exactly like the JS objects.
import '../modules/balance_ledger/balance_ledger.dart';
import '../modules/contact_redirects/contact_redirects.dart';
import '../utilities/js_values.dart';
import 'database_provider.dart';

Future<Rec?> idbGetTransactionById(String? transactionId) => dbPromise.getRecord('transactions', transactionId);

Future<List<Rec>> idbGetTransactions() => dbPromise.getAllRecords('transactions');

const Map<String, dynamic> transferCategory = {
  'name': 'انتقال',
  'icon': 'transfer',
  'color': 'basil',
  'id': 'transfer',
  'type': 'transfer',
};

Future<Rec?> _getById(String store, Object? id) =>
    jsTruthy(id) ? dbPromise.getRecord(store, id) : Future.value(null);

Future<Rec?> idbGetPopulatedTransaction(Rec? transaction) async {
  if (transaction == null) return null;

  final resourceId = jsTruthy(transaction['resource']) ? transaction['resource'] : null;
  final isTransferRecord = transaction['category'] == 'transfer';
  final destinationId = isTransferRecord && jsTruthy(transaction['destination']) ? transaction['destination'] : null;

  final category = isTransferRecord ? transferCategory : await _getById('categories', transaction['category']);

  Rec? resource;
  if (transaction['resourceType'] == 'contact') {
    resource = await _getById('contacts', resourceId);
  } else {
    // Backward/partial data fallback: if not found in wallets, try contacts.
    resource = await _getById('resources', resourceId) ?? await _getById('contacts', resourceId);
  }

  final populated = <String, dynamic>{...transaction, 'category': category, 'resource': resource};

  if (isTransferRecord) {
    Rec? destination;
    if (transaction['destinationType'] == 'contact') {
      destination = await _getById('contacts', destinationId);
    } else {
      destination = await _getById('resources', destinationId) ?? await _getById('contacts', destinationId);
    }
    populated['destination'] = destination == null ? null : {...destination};
  }
  return populated;
}

/// Populates like [idbGetPopulatedTransaction], but reads the categories,
/// wallets and contacts once instead of 2-3 lookups per transaction.
Future<List<Rec>> idbGetPopulatedTransactions() async {
  final db = dbPromise;
  final (allTransactions, categories, resources, contacts) = await (
    db.getAllRecords('transactions'),
    db.getAllRecords('categories'),
    db.getAllRecords('resources'),
    db.getAllRecords('contacts'),
  ).wait;

  Map<Object?, Rec> byId(List<Rec> records) => {for (final r in records) r['id']: r};
  final categoryById = byId(categories);
  final resourceById = byId(resources);
  final contactById = byId(contacts);

  Rec? getEntity(Object? id, Object? type) {
    if (!jsTruthy(id)) return null;
    if (type == 'contact') return contactById[id];
    // Backward/partial data fallback: if not found in wallets, try contacts.
    return resourceById[id] ?? contactById[id];
  }

  return [
    for (final transaction in allTransactions)
      () {
        final isTransferRecord = transaction['category'] == 'transfer';
        final populated = <String, dynamic>{
          ...transaction,
          'category': isTransferRecord ? transferCategory : categoryById[transaction['category']],
          'resource': getEntity(transaction['resource'], transaction['resourceType']),
        };
        if (isTransferRecord) {
          final destination = getEntity(transaction['destination'], transaction['destinationType']);
          populated['destination'] = destination == null ? null : {...destination};
        }
        return populated;
      }(),
  ];
}

/// Adds the transaction only when its id isn't stored yet.
Future<Rec?> idbStoreTransaction(Rec transaction) async {
  await dbPromise.transaction(() async {
    final existing = await dbPromise.getRecord('transactions', transaction['id']);
    if (existing == null) await dbPromise.putRecord('transactions', transaction);
  });
  return idbGetPopulatedTransaction(transaction);
}

/// Every insert, edit and deletion of a transaction goes through here. The
/// stored version is read in the same DB transaction, and the wallets /
/// contacts it touches move by the difference between it and the new
/// version, so the transaction and the balances are written together or not
/// at all.
Future<Rec?> idbSaveTransactionWithBalances(Rec transaction) async {
  final db = dbPromise;
  await db.transaction(() async {
    final storedTransaction = await db.getRecord('transactions', transaction['id']);
    final change = getBalanceChange(storedTransaction, transaction);

    // Older records may carry the wrong endpoint type, so fall back to the
    // other store like the rest of the app does
    final entities = <Object?, ({Rec entity, String kind})>{};
    for (final effect in change) {
      if (entities.containsKey(effect.id)) continue;
      final otherKind = effect.kind == 'wallet' ? 'contact' : 'wallet';
      var entity = await db.getRecord(_storeOf(effect.kind), effect.id);
      var entityKind = effect.kind;
      if (entity == null) {
        entity = await db.getRecord(_storeOf(otherKind), effect.id);
        entityKind = otherKind;
      }
      if (entity != null) entities[effect.id] = (entity: {...entity}, kind: entityKind);
    }

    // a contact side without a currency moves in the wallet side's currency
    String? walletCurrency;
    for (final target in entities.values) {
      if (target.kind == 'wallet') {
        final currency = target.entity['currency'];
        walletCurrency = currency == null ? null : '$currency';
        break;
      }
    }

    final changedIds = <Object?>{};
    for (final effect in change) {
      final target = entities[effect.id];
      if (target == null || effect.delta == 0) continue;

      if (target.kind == 'wallet') {
        final current = target.entity['currentBalance'];
        target.entity['currentBalance'] = roundBalance(jsNumber(jsTruthy(current) ? current : 0) + effect.delta);
      } else {
        target.entity['balance'] = addToContactBalance(
          target.entity['balance'] as Map?,
          jsTruthy(effect.currency) ? effect.currency : walletCurrency,
          effect.delta,
        );
      }
      changedIds.add(effect.id);
    }

    await db.putRecord('transactions', transaction);
    for (final id in changedIds) {
      final target = entities[id]!;
      // the old app versions still read the synced currentBalance
      await db.putRecord(_storeOf(target.kind), {
        ...target.entity,
        'lastModified': DateTime.now().millisecondsSinceEpoch,
      });
    }
  });

  return idbGetPopulatedTransaction(transaction);
}

String _storeOf(String kind) => kind == 'contact' ? 'contacts' : 'resources';

/// Derives every wallet's currentBalance from its openingBalance and all its
/// transactions, correcting any drift.
///
/// Wallets from before balances were derived have no openingBalance. With
/// [allowMigration] they get one that keeps the balance the user sees today
/// (openingBalance = currentBalance − Σ transactions). Only allow it when the
/// local transactions are complete: on local data at startup, or after a
/// successful sync, never in the middle of one.
Future<({int migrated, int corrected})> idbRebuildWalletBalances({bool allowMigration = false}) async {
  final db = dbPromise;
  final (transactions, snapshot) = await (
    db.getAllRecords('transactions'),
    db.getAllRecords('resources'),
  ).wait;
  final sums = sumBalanceEffects(transactions);

  var migrated = 0;
  var corrected = 0;
  await db.transaction(() async {
    for (final snapshotResource in snapshot) {
      if (!isWalletResource(snapshotResource)) continue;

      // A transaction saved since the read moved this balance and isn't in
      // the sums; the next rebuild takes care of it
      final resource = await db.getRecord('resources', snapshotResource['id']);
      if (resource == null ||
          resource['currentBalance'] != snapshotResource['currentBalance'] ||
          resource['openingBalance'] != snapshotResource['openingBalance']) {
        continue;
      }

      final sum = sums[resource['id']] ?? 0;

      if (!hasOpeningBalance(resource)) {
        if (!allowMigration) continue;
        final current = jsNumber(jsTruthy(resource['currentBalance']) ? resource['currentBalance'] : 0);
        await db.putRecord('resources', {
          ...resource,
          'openingBalance': roundBalance(current - sum),
          // pushed on the next sync, so other devices adopt it
          'lastModified': DateTime.now().millisecondsSinceEpoch,
        });
        migrated++;
        continue;
      }

      final currentBalance = roundBalance((resource['openingBalance'] as num) + sum);
      if (currentBalance != jsNumber(resource['currentBalance'])) {
        // derived on every device, so no need to bump lastModified and sync it
        await db.putRecord('resources', {...resource, 'currentBalance': currentBalance});
        corrected++;
      }
    }
  });

  return (migrated: migrated, corrected: corrected);
}

/// Derives every contact's balance from its openingBalance and the transfers
/// it's in (see modules/balance_ledger), correcting any drift: a sync loses
/// one side of a balance two devices changed offline, and a transfer moved to
/// a contact that replaced another one (modules/contact_redirects) keeps its
/// effect on the old one. Debt/claim records aren't part of it.
///
/// Contacts from before derived balances have no openingBalance. With
/// [allowMigration] they get one that keeps the balance the user sees today,
/// per currency (openingBalance = balance − Σ transfers). Only allow it when
/// the local transactions are complete, like for wallets.
Future<({int migrated, int corrected})> idbRebuildContactBalances({bool allowMigration = false}) async {
  final db = dbPromise;
  final (transactions, resources, snapshot) = await (
    db.getAllRecords('transactions'),
    db.getAllRecords('resources'),
    db.getAllRecords('contacts'),
  ).wait;

  final walletCurrencyById = <Object?, String?>{
    for (final resource in resources)
      if (isWalletResource(resource)) resource['id']: resource['currency'] as String?,
  };
  final sums = sumContactBalanceEffects(
    transactions,
    {for (final c in snapshot) c['id']},
    walletCurrencyById,
  );

  var migrated = 0;
  var corrected = 0;
  await db.transaction(() async {
    for (final snapshotContact in snapshot) {
      // its transfers and balance moved to the contact that replaced it
      if (isReplacedContact(snapshotContact)) continue;

      // A transfer saved since the read changed this balance and isn't in the
      // sums; the next rebuild takes care of it
      final contact = await db.getRecord('contacts', snapshotContact['id']);
      if (contact == null ||
          contact['lastModified'] != snapshotContact['lastModified'] ||
          !isSameContactBalance(contact['balance'] as Map?, snapshotContact['balance'] as Map?)) {
        continue;
      }

      final sum = sums[contact['id']] ?? const <String, num>{};

      if (!hasContactOpeningBalance(contact)) {
        if (!allowMigration) continue;
        await db.putRecord('contacts', {
          ...contact,
          'openingBalance': subtractContactBalances(contact['balance'] as Map?, sum),
          // pushed on the next sync, so other devices adopt it
          'lastModified': DateTime.now().millisecondsSinceEpoch,
        });
        migrated++;
        continue;
      }

      final balance = addContactBalances(contact['openingBalance'] as Map?, sum);
      if (!isSameContactBalance(balance, contact['balance'] as Map?)) {
        // derived on every device, so no need to bump lastModified and sync it
        await db.putRecord('contacts', {...contact, 'balance': balance});
        corrected++;
      }
    }
  });

  return (migrated: migrated, corrected: corrected);
}

Future<Rec?> idbUpdateTransaction(Rec transaction) async {
  await dbPromise.putRecord('transactions', transaction);
  return idbGetPopulatedTransaction(transaction);
}

Future<void> idbDeleteTransaction(String id) => dbPromise.deleteRecord('transactions', id);
