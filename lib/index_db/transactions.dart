// Port of the balance part of indexDB/transactions.js (client 1.24.7). The
// rest of the file (populated transactions, idbSaveTransactionWithBalances,
// idbRebuildContactBalances) comes with transactions (Phase 5) and contacts
// (Phase 10).
import '../modules/balance_ledger/balance_ledger.dart';
import '../utilities/js_values.dart';
import 'database_provider.dart';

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
