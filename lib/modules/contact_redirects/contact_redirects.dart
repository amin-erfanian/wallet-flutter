// Port of modules/contact-redirects/index.js. A contact's id comes from its
// phone (so the same person gets the same id on every device), or is a local
// one when it has none. Adding or editing the phone changes the id: the old
// record then stays as a deleted contact with `replacedBy` = the new id.
// Every device follows these redirects to move whatever still references the
// old id (also records created offline before it learned about the change).
import '../balance_ledger/balance_ledger.dart' show addContactBalances, hasContactOpeningBalance;

typedef _Rec = Map<String, dynamic>;

/// A contact merged into another one: deleted, pointing at its replacement.
bool isReplacedContact(Map<String, dynamic>? contact) =>
    contact?['isDeleted'] == true && contact?['replacedBy'] != null && contact?['replacedBy'] != '';

/// Old contact id -> the id it ends up as, following chains (a phone edited
/// more than once). A cycle stops before returning to where it started.
Map<Object?, Object?> buildContactRedirects(List<_Rec> contacts) {
  final byId = {for (final contact in contacts) contact['id']: contact};
  final redirects = <Object?, Object?>{};

  for (final contact in contacts) {
    if (!isReplacedContact(contact)) continue;

    var target = contact['replacedBy'];
    final visited = <Object?>{contact['id']};
    while (isReplacedContact(byId[target]) && !visited.contains(target)) {
      visited.add(target);
      target = byId[target]!['replacedBy'];
    }

    if (target != contact['id']) redirects[contact['id']] = target;
  }

  return redirects;
}

typedef SyncDiff = ({List<_Rec> serverToLocalUpdates, List<_Rec> localToServerUpdates});

/// Sync rule on top of "newer wins": a replaced contact stays replaced. A
/// device that changed the old contact before it learned it was replaced (a
/// transfer with it is enough) would otherwise bring it back as a duplicate
/// of the contact that replaced it.
SyncDiff keepContactsReplaced(List<_Rec> localData, List<_Rec> serverData, SyncDiff diff) {
  final localById = {for (final contact in localData) contact['id']: contact};
  final serverById = {for (final contact in serverData) contact['id']: contact};
  final serverToLocalUpdates = <_Rec>[];
  final localToServerUpdates = <_Rec>[];

  for (final serverContact in diff.serverToLocalUpdates) {
    final localContact = localById[serverContact['id']];
    if (isReplacedContact(localContact) && !isReplacedContact(serverContact)) {
      // newer, so devices without this rule adopt it too
      localToServerUpdates.add({...localContact!, 'lastModified': DateTime.now().millisecondsSinceEpoch});
    } else {
      serverToLocalUpdates.add(serverContact);
    }
  }

  for (final localContact in diff.localToServerUpdates) {
    final serverContact = serverById[localContact['id']];
    if (isReplacedContact(serverContact) && !isReplacedContact(localContact)) {
      serverToLocalUpdates.add(serverContact!);
    } else {
      localToServerUpdates.add(localContact);
    }
  }

  return (serverToLocalUpdates: serverToLocalUpdates, localToServerUpdates: localToServerUpdates);
}

Object? _redirectId(Object? id, Map<Object?, Object?> redirects) => redirects.containsKey(id) ? redirects[id] : id;

Object? _redirectIds(List ids, Map<Object?, Object?> redirects) {
  if (!ids.any(redirects.containsKey)) return ids;
  // two old ids may end up as the same contact
  final seen = <Object?>{};
  return [
    for (final id in ids)
      if (seen.add(_redirectId(id, redirects))) _redirectId(id, redirects),
  ];
}

// Wallet ids never collide with contact ids, and older records may carry the
// wrong resourceType, so ids are redirected whatever their type says
_Rec? _repoint(_Rec record, List<String> fields, Map<Object?, Object?> redirects) {
  final changes = <String, Object?>{};
  for (final field in fields) {
    final value = record[field];
    final redirected = value is List ? _redirectIds(value, redirects) : _redirectId(value, redirects);
    if (!identical(redirected, value) && redirected != value) changes[field] = redirected;
  }
  if (changes.isEmpty) return null;
  return {...record, ...changes, 'lastModified': DateTime.now().millisecondsSinceEpoch};
}

/// The record with its contact ids redirected, or null when none changed.
_Rec? repointTransaction(_Rec transaction, Map<Object?, Object?> redirects) =>
    _repoint(transaction, const ['resource', 'destination', 'contacts'], redirects);

_Rec? repointDebt(_Rec debt, Map<Object?, Object?> redirects) => _repoint(debt, const ['contact'], redirects);

_Rec? repointCheck(_Rec check, Map<Object?, Object?> redirects) => _repoint(check, const ['contacts'], redirects);

List<Object?> _union(Object? first, Object? second) {
  final seen = <Object?>{};
  return [
    for (final id in [...(first is List ? first : const []), ...(second is List ? second : const [])])
      if (seen.add(id)) id,
  ];
}

List<Object?> _dues(Object? dues) => dues is List ? [...dues] : const [];

/// A contact taking the id of a deleted one (its phone is now the deleted
/// contact's phone). The deleted contact's transactions come back with it:
/// - deleted by the user: they still point to it, so its balance and opening
///   balance are added
/// - itself replaced: they moved with its balance to the contact that
///   replaced it, so nothing of it is counted again here
/// If either one's balance isn't derived yet (no openingBalance), neither is
/// the result's (openingBalance: null): the migration derives it from the
/// merged balance.
_Rec restoreOverDeletedContact(_Rec deletedContact, _Rec contact) {
  final presence = deletedContact['presence'] is String && (deletedContact['presence'] as String).isNotEmpty
      ? deletedContact['presence']
      : (contact['presence'] is String && (contact['presence'] as String).isNotEmpty ? contact['presence'] : 'unknown');
  final restored = <String, dynamic>{
    ...contact,
    'id': deletedContact['id'],
    'isDeleted': false,
    'replacedBy': null,
    'sharedTransactionIds': _union(contact['sharedTransactionIds'], deletedContact['sharedTransactionIds']),
    'sharedBudgetIds': _union(contact['sharedBudgetIds'], deletedContact['sharedBudgetIds']),
    'dues': [..._dues(contact['dues']), ..._dues(deletedContact['dues'])],
    'presence': presence,
    'lastModified': DateTime.now().millisecondsSinceEpoch,
    // null, not left out: the server keeps a field a sync leaves out, so the
    // deleted contact's own openingBalance would come back
    'openingBalance': null,
  };

  if (isReplacedContact(deletedContact)) {
    return {
      ...restored,
      'balance': addContactBalances(contact['balance'] as Map?, const {}),
      if (hasContactOpeningBalance(contact)) 'openingBalance': addContactBalances(contact['openingBalance'] as Map?, const {}),
    };
  }

  return {
    ...restored,
    'balance': addContactBalances(contact['balance'] as Map?, deletedContact['balance'] as Map?),
    if (hasContactOpeningBalance(contact) && hasContactOpeningBalance(deletedContact))
      'openingBalance':
          addContactBalances(contact['openingBalance'] as Map?, deletedContact['openingBalance'] as Map?),
  };
}
