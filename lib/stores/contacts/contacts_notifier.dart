// Port of stores/contacts/{state,getter,actions}.js (Pinia store `contacts`,
// client 2.0). A contact's id is `phone:<phone>` (the same person on every
// device) or a local one; changing the phone replaces the contact (see
// modules/contact_redirects). Contacts are kept when deleted (isDeleted) so
// the deletion syncs. Same toasts and errors.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/contact_sort.dart';
import '../../index_db/contacts.dart';
import '../../libs/object_id.dart';
import '../../modules/contact_redirects/contact_redirects.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../services/contacts_service.dart' as contacts_service;
import '../../services/reminder_scheduler.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/js_values.dart';
import '../../utilities/user_facing_error.dart';
import '../reminder/reminder_notifier.dart';

export '../../index_db/simple_stores.dart' show Rec;

const String _duplicatePhoneMessage = 'قبلا مخاطبی با این شماره ثبت شده.';

/// A contact with this phone exists (already toasted).
class DuplicateContactError implements Exception, UserFacingError {
  const DuplicateContactError();
  @override
  String toString() => _duplicatePhoneMessage;
}

String readStoredContactSortMode() {
  try {
    final stored = localStorage.getItem(CONTACT_SORT_MODE_KEY);
    if (CONTACT_SORT_MODES.values.contains(stored)) return stored!;
  } catch (_) {}
  return CONTACT_SORT_MODES['CUSTOM']!;
}

/// A contact's dues: a list, or a single one from older versions.
List<Rec> dueListOf(Rec contact) {
  final dues = contact['dues'];
  if (dues is List) return [for (final d in dues) if (d is Map) Map<String, dynamic>.from(d)];
  if (dues is Map) return [Map<String, dynamic>.from(dues)];
  return const [];
}

class ContactsState {
  const ContactsState({this.contacts = const [], this.sortMode = 'custom'});

  final List<Rec> contacts;

  /// How the contacts page orders contacts. A per-device preference, not synced
  final String sortMode;

  ContactsState copyWith({List<Rec>? contacts, String? sortMode}) =>
      ContactsState(contacts: contacts ?? this.contacts, sortMode: sortMode ?? this.sortMode);

  /// sortedContacts: by index, the ones without one last.
  List<Rec> get sortedContacts {
    const maxSafe = 9007199254740991;
    num indexOf(Rec c) {
      final n = c['index'];
      return n is num ? n : maxSafe;
    }

    final list = [for (final c in contacts) if (c['isDeleted'] != true) c];
    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])]
      ..sort((a, b) {
        final d = indexOf(a.$2) - indexOf(b.$2);
        return d != 0 ? d.sign.toInt() : a.$1 - b.$1;
      });
    return [for (final e in indexed) e.$2];
  }

  Rec? contactById(Object? id) {
    for (final c in contacts) {
      if (c['id'] == id) return c;
    }
    return null;
  }
}

final contactsProvider = NotifierProvider<ContactsNotifier, ContactsState>(ContactsNotifier.new);

/// contactsStore.sortedContacts
final sortedContactsProvider = Provider<List<Rec>>((ref) => ref.watch(contactsProvider).sortedContacts);

Rec _plain(Rec r) => Map<String, dynamic>.from(jsonDecode(jsonEncode(r)) as Map);

// A copy of a contact the database can store
Rec _toStorableContact(Rec contact) {
  final plain = _plain(contact);
  return {
    ...plain,
    'sharedTransactionIds': [...(plain['sharedTransactionIds'] as List? ?? const [])],
    'sharedBudgetIds': [...(plain['sharedBudgetIds'] as List? ?? const [])],
    'dues': plain['dues'] is List ? [for (final d in plain['dues'] as List) if (d is Map) ({...d}..remove('_id'))] : [],
    'balance': {...(plain['balance'] as Map? ?? const {})},
    // null until the balance migration derives it
    'openingBalance': jsTruthy(plain['openingBalance']) ? {...(plain['openingBalance'] as Map)} : null,
    'lastModified': DateTime.now().millisecondsSinceEpoch,
  };
}

class ContactsNotifier extends Notifier<ContactsState> {
  /// Reloads what shows a contact's references after they moved to the
  /// contact that replaced them (debts, transactions, checks), set by app.dart.
  static Future<void> Function()? reloadReferencingStores;

  @override
  ContactsState build() => ContactsState(sortMode: readStoredContactSortMode());

  Future<List<Rec>> getServerContacts() async {
    try {
      final res = await contacts_service.getContacts();
      return [for (final r in res as List) Map<String, dynamic>.from(r as Map)];
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyContactsIntoServer(List<Rec> contacts) async {
    try {
      return await contacts_service.insertManyContactsIntoServer(contacts);
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<void> getContacts() async {
    final contacts = await idbGetContacts();
    final alive = [for (final c in contacts) if (c['isDeleted'] != true) c];
    state = state.copyWith(contacts: alive);

    // Fix contacts without index
    final withoutIndex = [for (final c in alive) if (c['index'] == null) c];
    if (withoutIndex.isNotEmpty) {
      num maxIndex = double.negativeInfinity;
      for (final c in alive) {
        final i = c['index'] is num ? c['index'] as num : 0;
        if (i > maxIndex) maxIndex = i;
      }
      for (var i = 0; i < withoutIndex.length; i++) {
        await idbUpdateContact({..._toStorableContact(withoutIndex[i]), 'index': jsNum(maxIndex + i + 1)});
      }
    }
  }

  String generateContactKey(Rec contact) {
    if (jsTruthy(contact['phone'])) return 'phone:${contact['phone']}';
    if (jsTruthy(contact['id'])) return '${contact['id']}';
    return 'local:${ObjectId().toHexString()}';
  }

  /// Returns the saved contact.
  Future<Rec> addContact(Rec contact) async {
    final contactId = generateContactKey(contact);

    // the stored one may be a deleted contact with this phone, which this one
    // takes over (see restoreOverDeletedContact)
    final storedContact = await idbGetContactById(contactId);
    if (state.contacts.any((c) => c['id'] == contactId) || (storedContact != null && storedContact['isDeleted'] != true)) {
      toast.error(_duplicatePhoneMessage);
      throw const DuplicateContactError();
    }
    final lastIndex = state.contacts.length;

    final newContact = <String, dynamic>{
      'id': contactId,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isPinned': false,
      'sharedTransactionIds': <Object?>[],
      'sharedBudgetIds': <Object?>[],
      'isDeleted': false,
      'replacedBy': null,
      'presence': 'unknown',
      'index': lastIndex,
      // no transfers yet: its balance is derived from here
      'balance': <String, Object?>{},
      'openingBalance': <String, Object?>{},
      ...contact, // including name, phone, note, icon, color
    };
    final contactToSave = storedContact != null ? restoreOverDeletedContact(storedContact, newContact) : newContact;

    await idbUpdateContact(contactToSave);
    state = state.copyWith(contacts: [...state.contacts, contactToSave]);

    // the restored contact's transactions and debts are its own again
    if (storedContact != null) await reloadContactReferences();
    return contactToSave;
  }

  Future<void> editContact(Rec contact) async {
    final newId = generateContactKey(contact);
    final updatedContact = {..._toStorableContact(contact), 'id': newId};

    if (contact['id'] == newId) {
      await idbUpdateContact(updatedContact);
      state = state.copyWith(contacts: [for (final c in state.contacts) c['id'] == updatedContact['id'] ? updatedContact : c]);
      // a new name or due date changes its reminders' text or time
      unawaited(rescheduleReminders());
      return;
    }

    // The phone was added or changed, so the id changes with it
    if (state.contacts.any((c) => c['id'] == newId)) {
      toast.error(_duplicatePhoneMessage);
      throw const DuplicateContactError();
    }

    // a deleted contact with this phone is taken over
    final storedContact = await idbGetContactById(newId);
    final contactToSave = storedContact != null
        ? restoreOverDeletedContact(storedContact, updatedContact)
        : {...updatedContact, 'isDeleted': false, 'replacedBy': null};

    // the new one first: the old one must never redirect to nothing
    await idbUpdateContact(contactToSave);
    await idbUpdateContact({...updatedContact, 'id': contact['id'], 'isDeleted': true, 'replacedBy': newId});

    state = state.copyWith(contacts: [
      for (final c in state.contacts)
        if (c['id'] != contact['id']) c,
      contactToSave,
    ]);

    await reloadContactReferences();
    unawaited(rescheduleReminders());
  }

  // Moves what references replaced contacts to the contacts that replaced
  // them, and reloads the stores showing it
  Future<void> reloadContactReferences() async {
    try {
      await idbRepointContactReferences();
      await Future.wait([getContacts(), if (reloadReferencingStores != null) reloadReferencingStores!()]);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error moving references to a replaced contact'});
    }
  }

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(CONTACT_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  /// Saves an order of contacts, given as ids, as their [field]: index for
  /// the contacts page, debtIndex for the debts page. Only the moved contacts
  /// are saved, with a new lastModified so the order syncs to the server.
  Future<void> reorderContacts(List<Object?> contactIds, String field) async {
    final positionById = {for (var i = 0; i < contactIds.length; i++) contactIds[i]: i};
    final moved = [
      for (final contact in state.contacts)
        if (positionById.containsKey(contact['id']) && contact[field] != positionById[contact['id']])
          {..._toStorableContact(contact), field: positionById[contact['id']]},
    ];
    if (moved.isEmpty) return;

    try {
      await Future.wait(moved.map(idbUpdateContact));
      final movedById = {for (final c in moved) c['id']: c};
      state = state.copyWith(contacts: [for (final c in state.contacts) movedById[c['id']] ?? c]);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error reordering contacts'});
    }
  }

  /// Removes one of the contact's settlement due dates, and its reminders.
  Future<void> deleteContactDue(Rec contact, Rec due) async {
    // older contacts may keep a single due as an object
    final dues = dueListOf(contact);
    // a due from before ids is the same object as the contact's
    bool isTheDue(Rec item) => jsTruthy(due['id']) ? item['id'] == due['id'] : const DeepEq().equals(item, due);

    await editContact(_plain({
      ...contact,
      'dues': [for (final item in dues) if (!isTheDue(item)) item],
    }));
    if (jsTruthy(due['id'])) {
      await ref.read(reminderProvider.notifier).deleteTargetReminders({'type': 'debt', 'id': due['id']});
    }
  }

  Future<void> deleteContact(Rec contact) async {
    await idbUpdateContact({..._toStorableContact(contact), 'isDeleted': true});

    // its due dates' reminders go with it; that reschedules too
    final reminderStore = ref.read(reminderProvider.notifier);
    for (final due in dueListOf(contact)) {
      if (jsTruthy(due['id'])) await reminderStore.deleteTargetReminders({'type': 'debt', 'id': due['id']});
    }

    unawaited(getContacts());
  }
}

/// Structural equality of the JSON-like maps a due is (the JS identity check
/// of a due from before ids: the same values here).
class DeepEq {
  const DeepEq();

  bool equals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !equals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!equals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
