// Port of modules/balance-ledger/index.js (client 1.24.7).
//
// Transactions are the source of truth for balances:
//   wallet.currentBalance = wallet.openingBalance + Σ effects of its transactions
// getBalanceEffects is the only place that knows how a transaction moves
// money; everything that changes, rebuilds or displays a balance goes
// through it.
//
// Records are JSON Maps (stored ones hold ids, populated ones objects), like
// the JS. Numbers follow JS: `Number()` for typed amounts, `Math.round` for
// rounding, a stable sort; whole results come back as ints (`jsNum`) so they
// store and compare like the JS numbers.
import '../../constants/currencies.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import '../../utilities/rec.dart';

export '../../utilities/rec.dart';

/// `value?.id ?? value ?? null`
Object? _idOf(Object? value) {
  if (value is Map) return value['id'] ?? value;
  return value;
}

num _toAmount(Object? value) {
  // stored amounts are numbers, only typed ones carry commas
  if (value is num) return value.isFinite ? value : 0;
  final amount = jsNumber(removeCommas(value ?? 0));
  return amount.isFinite ? jsNum(amount) : 0;
}

/// A currency key (en code) for a currency's en code, name or symbol.
String? resolveCurrencyKey(Object? currencyValue) {
  if (!jsTruthy(currencyValue)) return null;
  for (final currency in currencies) {
    if (currency['en'] == currencyValue ||
        currency['name'] == currencyValue ||
        currency['symbol'] == currencyValue) {
      final en = currency['en'];
      return jsTruthy(en) ? en as String : '$currencyValue';
    }
  }
  return '$currencyValue';
}

/// A contact's per-currency balance map with [delta] added to [currency].
Map<String, num> addToContactBalance(Map? balance, Object? currency, num delta) {
  final normalizedBalance = <String, num>{};
  for (final entry in (balance ?? const {}).entries) {
    final key = resolveCurrencyKey(entry.key);
    if (key != null) {
      // Number(map[key] || 0) + Number(amount || 0)
      normalizedBalance[key] = jsNum(
        jsNumber(jsTruthy(normalizedBalance[key]) ? normalizedBalance[key] : 0) +
            jsNumber(jsTruthy(entry.value) ? entry.value : 0),
      );
    }
  }

  final key = resolveCurrencyKey(currency);
  if (key != null) {
    normalizedBalance[key] = jsNum(
      jsNumber(jsTruthy(normalizedBalance[key]) ? normalizedBalance[key] : 0) + delta,
    );
  }
  return normalizedBalance;
}

bool isTransfer(Rec? transaction) =>
    _idOf(transaction?['category']) == 'transfer' || transaction?['type'] == 'transfer';

/// One balance a transaction moves.
class BalanceEffect {
  const BalanceEffect({required this.kind, required this.id, required this.currency, required this.delta});

  /// 'wallet' | 'contact'
  final String kind;
  final Object? id;
  final String? currency;
  final num delta;

  BalanceEffect withDelta(num delta) =>
      BalanceEffect(kind: kind, id: id, currency: currency, delta: delta);

  @override
  bool operator ==(Object other) =>
      other is BalanceEffect &&
      other.kind == kind &&
      other.id == id &&
      other.currency == currency &&
      other.delta == delta;

  @override
  int get hashCode => Object.hash(kind, id, currency, delta);

  @override
  String toString() => '{kind: $kind, id: $id, currency: $currency, delta: $delta}';
}

/// How a transaction changes the balances it touches. Works on stored records
/// (ids) and populated ones (objects). A deleted transaction changes nothing.
List<BalanceEffect> getBalanceEffects(Rec? transaction) {
  if (transaction == null || jsTruthy(transaction['isDeleted'])) return const [];

  final amount = _toAmount(transaction['amount']);
  final sourceKind = transaction['resourceType'] == 'contact' ? 'contact' : 'wallet';
  // commission is always paid by a wallet source
  final num commission = sourceKind == 'wallet' && jsTruthy(transaction['hasCommission'])
      ? _toAmount(transaction['commissionAmount'])
      : 0;
  final currencyValue = transaction['currency'];
  final String? currency = jsTruthy(currencyValue) ? '$currencyValue' : null;
  final sourceId = _idOf(transaction['resource']);

  if (isTransfer(transaction)) {
    final destinationKind = transaction['destinationType'] == 'contact' ? 'contact' : 'wallet';
    return [
      BalanceEffect(kind: sourceKind, id: sourceId, currency: currency, delta: jsNum(-(amount + commission))),
      BalanceEffect(
        kind: destinationKind,
        id: _idOf(transaction['destination']),
        currency: currency,
        delta: amount,
      ),
    ].where((effect) => jsTruthy(effect.id)).toList();
  }

  final signedAmount = transaction['type'] == 'income' ? amount : -amount;
  return jsTruthy(sourceId)
      ? [BalanceEffect(kind: sourceKind, id: sourceId, currency: currency, delta: jsNum(signedAmount - commission))]
      : const [];
}

/// Effects needed to turn a stored transaction into its new version
/// ([before] = null for an insert, [after] = null or isDeleted for a deletion).
List<BalanceEffect> getBalanceChange(Rec? before, Rec? after) => [
      for (final effect in getBalanceEffects(before)) effect.withDelta(jsNum(-effect.delta)),
      ...getBalanceEffects(after),
    ];

/// Σ effects per entity id.
Map<Object?, num> sumBalanceEffects(Iterable<Rec> transactions) {
  final sums = <Object?, num>{};
  for (final transaction in transactions) {
    for (final effect in getBalanceEffects(transaction)) {
      sums[effect.id] = jsNum((sums[effect.id] ?? 0) + effect.delta);
    }
  }
  return sums;
}

/// Floating point sums of decimal currencies drift by tiny fractions.
num roundBalance(num value) => jsNum(jsRound(value * 1e6) / 1e6);

// Contacts
//   contact.balance[currency] = contact.openingBalance[currency]
//                               + Σ effects of its transfers in that currency
// (+ they owe us, - we owe them). Debt/claim records aren't transactions:
// they're summed apart, unpaid ones only (see stores/debt/getter.js).

/// A contact's per-currency balance map: currency keys resolved, rounded, no zeros.
Map<String, num> normalizeContactBalance(Map? balance) {
  final normalized = <String, num>{};
  for (final entry in addToContactBalance(balance, null, 0).entries) {
    final amount = jsNumber(entry.value);
    final rounded = roundBalance(jsTruthy(amount) ? amount : 0);
    if (rounded != 0) normalized[entry.key] = rounded;
  }
  return normalized;
}

Map<String, num> _combineContactBalances(Map? balance, Map? otherBalance, int sign) {
  Map? combined = balance;
  for (final entry in (otherBalance ?? const {}).entries) {
    final amount = jsNumber(entry.value);
    combined = addToContactBalance(combined, entry.key, sign * (jsTruthy(amount) ? amount : 0));
  }
  return normalizeContactBalance(combined);
}

Map<String, num> addContactBalances(Map? balance, Map? otherBalance) =>
    _combineContactBalances(balance, otherBalance, 1);

Map<String, num> subtractContactBalances(Map? balance, Map? otherBalance) =>
    _combineContactBalances(balance, otherBalance, -1);

bool isSameContactBalance(Map? balance, Map? otherBalance) {
  final normalized = normalizeContactBalance(balance);
  final otherNormalized = normalizeContactBalance(otherBalance);
  return normalized.length == otherNormalized.length &&
      normalized.keys.every((currency) => normalized[currency] == otherNormalized[currency]);
}

/// `Boolean(contact?.openingBalance) && typeof contact.openingBalance === 'object'`
bool hasContactOpeningBalance(Rec? contact) {
  final opening = contact?['openingBalance'];
  return opening is Map || opening is List;
}

/// Σ transfer effects per contact and currency. A contact side without a
/// currency moves in the wallet side's currency (like
/// idbSaveTransactionWithBalances). Older records may carry the wrong
/// endpoint type, so contacts are recognized by id.
///
/// Returns contact id -> balance map.
Map<Object?, Map<String, num>> sumContactBalanceEffects(
  Iterable<Rec> transactions,
  Set<Object?> contactIds,
  Map<Object?, String?> walletCurrencyById,
) {
  final sums = <Object?, Map<String, num>>{};
  for (final transaction in transactions) {
    final effects = getBalanceEffects(transaction);
    String? walletCurrency;
    for (final effect in effects) {
      final currency = walletCurrencyById[effect.id];
      if (jsTruthy(currency)) {
        walletCurrency = currency;
        break;
      }
    }

    for (final effect in effects) {
      if (!contactIds.contains(effect.id)) continue;
      sums[effect.id] = addToContactBalance(
        sums[effect.id],
        jsTruthy(effect.currency) ? effect.currency : walletCurrency,
        effect.delta,
      );
    }
  }
  for (final id in sums.keys.toList()) {
    sums[id] = normalizeContactBalance(sums[id]);
  }
  return sums;
}

bool isWalletResource(Rec? resource) =>
    resource != null &&
    resource['type'] != 'contact' &&
    !jsTruthy(resource['phone']) &&
    !jsTruthy(resource['sharedTransactionIds']);

bool hasOpeningBalance(Rec? resource) {
  final opening = resource?['openingBalance'];
  return opening is num && opening.isFinite;
}

int _compareCreatedAt(Object a, Object b) {
  if (a == b) return 0;
  // ISO creation times sort as plain strings
  if (a is num && b is num) return b > a ? 1 : -1;
  return '$b'.compareTo('$a') > 0 ? 1 : -1;
}

/// Same order as the transaction list: newest date first, then newest created.
List<Rec> sortNewestFirst(List<Rec> transactions) {
  final count = transactions.length;
  // 100k transactions share a few thousand dates, parse each once
  final dateKeys = <Object?, int>{};
  final dates = List<int>.filled(count, 0);
  final createdAts = List<Object>.filled(count, '');
  for (var index = 0; index < count; index++) {
    final date = transactions[index]['date'];
    dates[index] = dateKeys.putIfAbsent(date, () => jalaaliDateKey(date));
    final createdAt = transactions[index]['createdAt'];
    createdAts[index] = jsTruthy(createdAt) ? createdAt as Object : '';
  }

  final order = jsSorted<int>(List.generate(count, (i) => i), (a, b) {
    if (dates[a] != dates[b]) return dates[b] - dates[a];
    // only needed on the same date
    return _compareCreatedAt(createdAts[a], createdAts[b]);
  });
  return [for (final index in order) transactions[index]];
}

/// The newer-effect sum of one wallet.
typedef WalletNewerSum = ({Object? walletId, num newerSum});

/// For one transaction, see [computeNewerEffects].
class NewerEffect {
  NewerEffect({this.walletId, this.newerSum, this.destination});
  Object? walletId;
  num? newerSum;
  WalletNewerSum? destination;
}

/// For each transaction of a wallet source: that wallet, and the Σ effects on
/// it of every newer transaction. It depends on the transactions only, so a
/// changed wallet balance needs no new pass:
///   balance right after the transaction = current balance − newerSum
/// Nothing is stored, so inserting, editing or deleting an older transaction
/// is reflected on the next render.
/// A transfer into a wallet also gets the same for its destination; a
/// transfer from a contact gets only that (no walletId).
Map<Object?, NewerEffect> computeNewerEffects(List<Rec> transactions) {
  final newerSums = <Object?, num>{};
  final newerEffects = <Object?, NewerEffect>{};

  for (final transaction in sortNewestFirst(transactions)) {
    final effect = NewerEffect();
    final sourceId = _idOf(transaction['resource']);
    if (transaction['resourceType'] != 'contact' && jsTruthy(sourceId)) {
      effect.walletId = sourceId;
      effect.newerSum = newerSums[sourceId] ?? 0;
    }
    final destinationId = _idOf(transaction['destination']);
    if (isTransfer(transaction) &&
        transaction['destinationType'] != 'contact' &&
        jsTruthy(destinationId)) {
      effect.destination = (walletId: destinationId, newerSum: newerSums[destinationId] ?? 0);
    }
    if (jsTruthy(effect.walletId) || effect.destination != null) {
      newerEffects[transaction['id']] = effect;
    }
    for (final e in getBalanceEffects(transaction)) {
      newerSums[e.id] = jsNum((newerSums[e.id] ?? 0) + e.delta);
    }
  }

  return newerEffects;
}

/// The source wallet's balance right after each transaction.
/// [transactions]: every non-deleted transaction; [currentBalances]: wallet
/// id -> currentBalance. Returns transaction id -> balance after it.
Map<Object?, num> computeRunningBalances(List<Rec> transactions, Map<Object?, num> currentBalances) {
  final balanceAfter = <Object?, num>{};
  computeNewerEffects(transactions).forEach((id, effect) {
    final balance = currentBalances[effect.walletId];
    if (currentBalances.containsKey(effect.walletId) && balance != null) {
      balanceAfter[id] = roundBalance(balance - (effect.newerSum ?? 0));
    }
  });
  return balanceAfter;
}
