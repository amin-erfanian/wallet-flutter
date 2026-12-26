// Ports of sync-service/contacts.js and sync-service/debts.js:
// last-write-wins on `lastModified` (diffForSync); a replaced contact stays
// replaced (keepContactsReplaced).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/simple_stores.dart' show Rec, idbGetContacts, idbGetDebts, idbPutMany;
import '../modules/contact_redirects/contact_redirects.dart';
import '../services/reminder_scheduler.dart';
import '../stores/contacts/contacts_notifier.dart';
import '../stores/debt/debt_notifier.dart';
import 'sync_diff.dart';

Future<void> contactsInitialSync(ProviderContainer container) async {
  final contactsStore = container.read(contactsProvider.notifier);
  final (localData, serverData) = await (idbGetContacts(), contactsStore.getServerContacts()).wait;

  final diff = keepContactsReplaced(localData, serverData, diffForSync(localData, serverData));

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('contacts', diff.serverToLocalUpdates);
    unawaited(contactsStore.getContacts());
    // due dates added, moved or removed on another device move their
    // reminders, and a renamed contact's text changes
    unawaited(rescheduleReminders());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    final updated = await contactsStore.insertManyContactsIntoServer(diff.localToServerUpdates);
    if (updated is List && updated.isNotEmpty) {
      await idbPutMany('contacts', <Rec>[for (final c in updated) Map<String, dynamic>.from(c as Map)]);
    }
    unawaited(contactsStore.getContacts());
  }
}

Future<void> debtsInitialSync(ProviderContainer container) async {
  final debtStore = container.read(debtProvider.notifier);
  final (localData, serverData) = await (idbGetDebts(), debtStore.getServerDebts()).wait;

  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('debts', diff.serverToLocalUpdates);
    unawaited(debtStore.getDebts());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await debtStore.insertManyDebtsIntoServer(diff.localToServerUpdates);
  }
}
