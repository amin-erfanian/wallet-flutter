// Port of composables/useResourceForm.composable.js: the shared state and
// handlers of the resource forms (bank / non-bank). With an existing resource
// the form edits it instead of creating one.
//
// A ChangeNotifier instead of refs; the forms rebuild on it. The add flow
// keeps one per type, so going back to type selection mid-flow keeps what was
// typed (the Vue forms stayed mounted).
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../modules/balance_ledger/balance_ledger.dart' show roundBalance;
import '../composables/use_main_currency.dart';
import '../utilities/transaction_currency_utilities.dart' show isRialOrToman;
import '../stores/resource/resource_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../utilities/data_convertor_utilities.dart';
import '../utilities/js_values.dart';

const String _persianDigits = '۰۱۲۳۴۵۶۷۸۹';
const String _englishDigits = '0123456789';

/// Filled in by Phase 5 (transaction store): records the difference of an
/// edited wallet balance as a مغایرت‌گیری transaction. Until then an edited
/// wallet's balance can't be changed (the field is read-only).
class ResourceFormHooks {
  static Future<void> Function(WidgetRef ref, {required String resourceId, required String balance})?
      addBalanceAdjustment;

  static bool get canAdjustBalance => addBalanceAdjustment != null;
}

/// useResourceForm's balanceAdjustment: what the confirmation shows.
class BalanceAdjustment {
  const BalanceAdjustment({
    required this.payload,
    required this.difference,
    required this.from,
    required this.to,
    required this.currency,
  });

  final Map<String, dynamic> payload;
  final num difference;
  final num from;
  final num to;
  final String currency;
}

class ResourceForm extends ChangeNotifier {
  ResourceForm(this.type,
      {required this.icon, this.existingResource, required String defaultCurrency, MainCurrency? currencies})
      // ignore: prefer_initializing_formals
      : _defaultCurrency = defaultCurrency,
        _currencies = currencies ?? const MainCurrency(mainCurrency: null) {
    resource = _initialResource();
  }

  /// Reads the user's currency like `userStore.currency?.name`.
  factory ResourceForm.of(
    WidgetRef ref,
    String type, {
    required String icon,
    Map<String, dynamic>? existingResource,
  }) =>
      ResourceForm(
        type,
        icon: icon,
        existingResource: existingResource,
        defaultCurrency: '${ref.read(userProvider).currency['name'] ?? ''}',
        currencies: ref.read(mainCurrencyProvider),
      );

  final String type;
  final String icon;
  final Map<String, dynamic>? existingResource;
  final String _defaultCurrency;
  final MainCurrency _currencies;

  bool get isEditing => existingResource != null;

  late Map<String, dynamic> resource;

  Map<String, dynamic> _createResource() => {
        'name': '',
        'currentBalance': '0',
        'currency': _defaultCurrency,
        'type': type,
        'cardNumber': '',
        'accountNumber': '',
        'bankKey': null,
        'color': 'pale-blue',
        'icon': icon,
        'smsReadingEnabled': false,
        'smsPhoneNumbers': <String>[],
      };

  // A copy, so edits stay in the form until submit; the balance is stored
  // as a number but typed with commas, and in the main unit when the wallet
  // is in the other one of toman and rial (saved back in its own)
  Map<String, dynamic> _copyExistingResource() {
    final existing = existingResource!;
    return {
      ..._createResource(),
      ...existing,
      'name': existing['name'] ?? '',
      'cardNumber': existing['cardNumber'] ?? '',
      'accountNumber': existing['accountNumber'] ?? '',
      'currentBalance': formatNumberWithCommas(jsNumberToString(roundBalance(
          _currencies.mainUnitAmount(existing['currentBalance'] ?? 0, existing['currency'])))),
      'smsReadingEnabled': existing['smsReadingEnabled'] ?? false,
      'smsPhoneNumbers': [for (final n in (existing['smsPhoneNumbers'] as List? ?? const [])) '$n'],
    };
  }

  Map<String, dynamic> _initialResource() => isEditing ? _copyExistingResource() : _createResource();

  void resetResource() {
    resource = _initialResource();
    notifyListeners();
  }

  /// Sets fields and rebuilds the form (`resource.value.x = y`).
  void update(Map<String, dynamic> changes) {
    resource = {...resource, ...changes};
    notifyListeners();
  }

  String get name => '${resource['name'] ?? ''}';
  String get currentBalance => '${resource['currentBalance'] ?? ''}';
  String get currency => '${resource['currency'] ?? ''}';
  List<String> get smsPhoneNumbers => [for (final n in resource['smsPhoneNumbers'] as List) '$n'];

  /// Stores a typed balance (Persian digits allowed) with thousands commas.
  /// Returns false when the value was rejected.
  bool setCurrentBalanceValue(String rawValue) {
    final value = (removeCommas(rawValue) ?? '').replaceAllMapped(
      RegExp('[۰-۹]'),
      (m) => _englishDigits[_persianDigits.indexOf(m[0]!)],
    );

    final allowedCharacters = RegExp(r'^(?!0)[0-9]*$');
    if (!allowedCharacters.hasMatch(value) || value.length > 15) {
      // the field puts back what the form holds
      notifyListeners();
      return false;
    }

    update({'currentBalance': formatNumberWithCommas(value)});
    return true;
  }

  /// The unit the balance is shown and typed in.
  String get shownCurrency {
    final shown = _currencies.mainUnitOf(resource['currency']);
    return jsTruthy(shown) ? '$shown' : currency;
  }

  // the payload with its balance back in the wallet's own unit
  Map<String, dynamic> _toStoredPayload(Map<String, dynamic> payload) {
    final shown = _currencies.mainUnitOf(payload['currency']);
    if (!jsTruthy(shown) || shown == payload['currency']) return payload;
    final typed = jsNumber(removeCommas(jsTruthy(payload['currentBalance']) ? '${payload['currentBalance']}' : '0'));
    final balance = _currencies.convertToCurrency(typed.isNaN ? 0 : typed, shown, payload['currency']);
    return {...payload, 'currentBalance': jsNumberToString(roundBalance(balance))};
  }

  // toman and rial are one money: picking the shown one of the two keeps the
  // wallet's own unit (its transactions are in it)
  void handleSelectCurrency(Map<String, dynamic> currency) {
    final isSameMoney = isRialOrToman(currency['name']) && isRialOrToman(resource['currency']);
    if (!isSameMoney) {
      update({'currency': currency['name']});
    } else {
      notifyListeners();
    }
  }

  bool buttonLoading = false;
  bool isLoadingComplete = false;

  void _setLoading({bool? loading, bool? complete}) {
    if (loading != null) buttonLoading = loading;
    if (complete != null) isLoadingComplete = complete;
    if (!_disposed) notifyListeners();
  }

  // compared as the form shows it, so formatting alone isn't a difference
  num _shownExistingBalance() =>
      jsNumber(removeCommas(_copyExistingResource()['currentBalance'] ?? '0') ?? '0');

  num _typedBalance(Map<String, dynamic> payload) {
    final balance = '${payload['currentBalance'] ?? ''}';
    return jsNumber(removeCommas(balance.isEmpty ? '0' : balance));
  }

  num _getBalanceDifference(Map<String, dynamic> payload) =>
      isEditing ? roundBalance(_typedBalance(payload) - _shownExistingBalance()) : 0;

  /// An edited wallet's balance isn't overwritten: the difference is recorded
  /// as a مغایرت‌گیری transaction, after the user confirms it. Returns null
  /// when the balance didn't change.
  BalanceAdjustment? balanceAdjustmentFor(Map<String, dynamic> payload) {
    final difference = _getBalanceDifference(payload);
    if (!jsTruthy(difference)) return null;
    return BalanceAdjustment(
      payload: payload,
      difference: difference,
      from: _shownExistingBalance(),
      to: _typedBalance(payload),
      currency: '${_currencies.mainUnitOf(payload['currency']) ?? payload['currency'] ?? ''}',
    );
  }

  /// Creates (or, when editing, updates) the resource, plays the loading
  /// tick, then calls [onDone]. The caller asks for a changed balance's
  /// confirmation first (see [balanceAdjustmentFor]).
  Future<void> submitResource(
    WidgetRef ref,
    Map<String, dynamic> payload, {
    Future<void> Function()? afterSave,
    required VoidCallback onDone,
  }) async {
    final difference = _getBalanceDifference(payload);
    final resourceStore = ref.read(resourceProvider.notifier);

    final storedPayload = _toStoredPayload(payload);
    _setLoading(loading: true);
    try {
      if (isEditing) {
        await resourceStore.editResource(storedPayload);
        if (jsTruthy(difference)) {
          await ResourceFormHooks.addBalanceAdjustment?.call(
            ref,
            resourceId: '${payload['id']}',
            balance: '${storedPayload['currentBalance']}',
          );
        }
      } else {
        await resourceStore.createResource(storedPayload);
      }
      await afterSave?.call();

      _setLoading(complete: true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      onDone();
    } finally {
      _setLoading(loading: false, complete: false);
    }
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
