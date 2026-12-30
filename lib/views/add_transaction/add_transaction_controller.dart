// The state of add-transaction-view.vue + add-transaction/main.component.vue.
// The Vue watchers of both files become explicit steps run by the setters:
//  * the type picks its default category (none for a transfer) and a
//    non-transfer drops the destination;
//  * a contact as the resource (or the source of a transfer) can't have a
//    commission, and only expenses and transfers can;
//  * the currency follows the wallet (resource, else a transfer's wallet
//    destination) or, with contacts only, the user's pick;
//  * a commission follows the amount and the transfer type;
//  * settling a debt converts the amount when the wallet's currency differs;
//  * a forced currency (1.25, an installment in its loan's currency) is the
//    currency whatever is picked; a wallet in another one is refused.
import '../../composables/use_main_currency.dart';
import '../../components/shared/resource_bottom_sheet_component.dart' show isContactParty;
import '../../plugins/toast/toast.dart';
import '../../utilities/credit_repayment_utilities.dart';
import '../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';
import '../../utilities/persian_to_english_digits_utilities.dart';
import '../../utilities/transaction_currency_utilities.dart';
import '../../utilities/transfer_fee_utilities.dart';
import 'transaction_form.dart';

// rial and toman are the same money, so either one
const List<String> _rialToman = ['ریال', 'تومان'];

/// What the form reads from the stores; given again on every build.
class AddTransactionDefaults {
  const AddTransactionDefaults({
    this.selectedResource,
    this.defaultResource,
    this.defaultExpenseCategory,
    this.defaultIncomeCategory,
    this.commissionType = 'card',
    this.mainCurrency = const MainCurrency(mainCurrency: null),
  });

  final Rec? selectedResource;
  final Rec? defaultResource;
  final Rec? defaultExpenseCategory;
  final Rec? defaultIncomeCategory;
  final String commissionType;
  final MainCurrency mainCurrency;
}

class AddTransactionController extends TransactionFormModel {
  AddTransactionController(this._defaults, {Rec? prefill, this.forceCurrency}) {
    if (prefill != null) {
      _applyPrefill(prefill);
    } else {
      _transaction = _buildDefaultTransaction();
    }
    _modelReplaced();
  }

  AddTransactionDefaults _defaults;

  /// The only currency the transaction may have: only wallets in it can be
  /// used, another one is refused with a message. null allows any.
  final String? forceCurrency;

  bool get _isForced => jsTruthy(forceCurrency);

  late Rec _transaction;
  Rec get transaction => _transaction;

  /// Settling a contact's debt/claim (single-debt): {amount, currency}. No
  /// wallet is picked for the user, only wallets in its currency are offered,
  /// and the amount follows the picked wallet's currency.
  Rec? _settlement;

  // the amount last set from the settlement: once the user changes it, it's theirs
  String? _settlementAmount;

  /// Fallback currency the user can pick when the resource is a contact with
  /// no wallet destination.
  String _userSelectedCurrency = '';

  bool _hasCommission = false;
  String _commissionAmount = '';
  @override
  bool get hasCommission => _hasCommission;
  @override
  String get commissionAmount => _commissionAmount;
  @override
  String get commissionType => _defaults.commissionType;

  bool buttonLoading = false;
  bool isLoadingComplete = false;

  @override
  String get type => '${_transaction['type']}';
  @override
  Rec? get resource => _asRec(_transaction['resource']);
  @override
  Rec? get destination => _asRec(_transaction['destination']);
  @override
  Object? get category => _transaction['category'];
  @override
  String get amount => '${_transaction['amount'] ?? ''}';
  @override
  String get date => '${_transaction['date']}';
  @override
  String get description => '${_transaction['description'] ?? ''}';

  static Rec? _asRec(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;

  // ---------- add-transaction-view ----------

  @override
  String get amountLabel => isCreditPurchase ? 'مبلغ خرید' : 'مبلغ';

  // a debt isn't settled with credit
  @override
  bool get withCredit => _settlement == null;

  @override
  List<String>? get walletCurrencies {
    final currency = _settlement?['currency'];
    if (!jsTruthy(currency)) return null;
    return _rialToman.contains(currency) ? _rialToman : ['$currency'];
  }

  Rec _buildDefaultTransaction() => {
        'type': 'expense',
        'currency': '',
        // a settlement or a forced currency leaves the wallet to the user
        'resource': _settlement != null || _isForced ? null : (_defaults.selectedResource ?? _defaults.defaultResource),
        'resourceType': '',
        'category': _defaults.defaultExpenseCategory,
        'destination': null,
        'destinationType': '',
        'amount': '',
        'date': getCurrentJalaaliDateTime(),
        'description': '',
        'remainingResourceBalance': null,
        'hasCommission': false,
        'commissionAmount': '',
      };

  void _applyPrefill(Rec input) {
    final prefill = {...input}..remove('settlement');
    final settlement = input['settlement'];
    _settlement = settlement is Map ? Map<String, dynamic>.from(settlement) : null;
    final base = _buildDefaultTransaction();
    final prefillType = prefill['type'];
    final type = prefillType == 'income' || prefillType == 'expense' || prefillType == 'transfer'
        ? '$prefillType'
        : '${base['type']}';

    _transaction = {
      ...base,
      ...prefill,
      'type': type,
      'resource': jsTruthy(prefill['resource']) ? prefill['resource'] : base['resource'],
      'category': jsTruthy(prefill['category'])
          ? prefill['category']
          : (type == 'income'
              ? _defaults.defaultIncomeCategory
              : type == 'transfer'
                  ? 'transfer'
                  : _defaults.defaultExpenseCategory),
      'destination': jsTruthy(prefill['destination']) ? prefill['destination'] : base['destination'],
      'amount': prefill['amount'] != null ? formatNumberWithCommas('${prefill['amount']}') : base['amount'],
      'date': jsTruthy(prefill['date']) ? prefill['date'] : base['date'],
      'description': prefill.containsKey('description') ? prefill['description'] : base['description'],
      'hasCommission': prefill['hasCommission'] ?? base['hasCommission'],
      'commissionAmount': prefill['commissionAmount'] ?? base['commissionAmount'],
    };
    _settlementAmount = _settlement != null ? '${_transaction['amount']}' : null;
    _dropCreditResource();
  }

  /// main.component's immediate watchers on a new model (opened, prefilled).
  void _modelReplaced() {
    // A new model starts from its own currency, e.g. settling a claim in dollars
    _userSelectedCurrency = jsTruthy(_transaction['currency'])
        ? '${_transaction['currency']}'
        : '${_defaults.mainCurrency.mainCurrency?['name'] ?? ''}';
    _transaction['resourceType'] = _partyType(resource);
    _transaction['destinationType'] = _partyType(destination);
    // the type watcher (immediate): a category of another type is dropped
    _typeChanged(null);
    _dropForbiddenCommission();
    _syncCurrency();
  }

  /// The stores changed (useSharedStore / useResourceStore refs).
  void updateDefaults(AddTransactionDefaults defaults) {
    final old = _defaults;
    _defaults = defaults;
    var changed = false;

    // Only adopt the default resource when none is set yet, so a prefilled
    // or picked one isn't overwritten. A settlement leaves the pick to the user.
    if (!identical(old.defaultResource, defaults.defaultResource) &&
        _transaction['resource'] == null &&
        _settlement == null &&
        !_isForced &&
        defaults.defaultResource != null) {
      _setResourceValue(defaults.defaultResource);
      changed = true;
    }

    if ((!identical(old.defaultExpenseCategory, defaults.defaultExpenseCategory) ||
            !identical(old.defaultIncomeCategory, defaults.defaultIncomeCategory)) &&
        type != 'transfer') {
      _transaction['category'] = type == 'expense' ? defaults.defaultExpenseCategory : defaults.defaultIncomeCategory;
      changed = true;
    }

    if (old.commissionType != defaults.commissionType && _hasCommission) {
      _setDefaultCommission();
      _emitCommission();
      changed = true;
    }

    if (old.mainCurrency.mainCurrency?['name'] != defaults.mainCurrency.mainCurrency?['name']) changed = true;
    if (changed) {
      _syncCurrency();
      notifyListeners();
    }
  }

  // ---------- setters (the v-model writes) ----------

  @override
  void setType(String newType) {
    final oldType = type;
    if (newType == oldType) return;
    _transaction['type'] = newType;
    _typeChanged(oldType);
    _dropForbiddenCommission();
    _syncCurrency();
    notifyListeners();
  }

  // credit is only for buying
  void _dropCreditResource() {
    if (type != 'expense' && isCreditWallet(resource)) _setResourceValue(_defaults.defaultResource);
  }

  void _typeChanged(String? oldType) {
    final newType = type;
    // main.component: a category of another type is dropped
    if (newType != 'transfer' && _asRec(category)?['type'] != newType) _transaction['category'] = null;
    if (newType != 'expense' && newType != 'transfer') {
      _hasCommission = false;
      _commissionAmount = '';
      _emitCommission();
    }
    if (newType == 'transfer') {
      _transaction['category'] = 'transfer';
    }
    if (oldType == null) return;
    _dropCreditResource();
    // add-transaction-view: a changed type takes its default category
    if (newType != 'transfer') {
      _transaction['destination'] = null;
      _transaction['destinationType'] = '';
      _transaction['category'] =
          newType == 'expense' ? _defaults.defaultExpenseCategory : _defaults.defaultIncomeCategory;
    }
  }

  // Both sides may be contacts (money from one contact straight to another),
  // never the same wallet or contact
  @override
  void setResource(Rec? value) {
    if (destination?['id'] != null && destination?['id'] == value?['id']) {
      _transaction['destination'] = null;
      _transaction['destinationType'] = '';
    }
    _setResourceValue(value);
    _warnIfWrongCurrency(value);
    _dropForbiddenCommission();
    _syncCurrency();
    notifyListeners();
  }

  void _warnIfWrongCurrency(Rec? resource) {
    final error = getWalletCurrencyError(resource, forceCurrency);
    if (error.isNotEmpty) toast.error(error);
  }

  /// Why the transaction can't be saved with the forced currency, or ''.
  String get currencyError => getTransactionCurrencyError(_transaction, forceCurrency);

  void _setResourceValue(Rec? value) {
    _transaction['resource'] = value;
    _transaction['resourceType'] = _partyType(value);
  }

  @override
  void setDestination(Rec? value) {
    if (resource?['id'] != null && resource?['id'] == value?['id']) _setResourceValue(null);
    _transaction['destination'] = value;
    _transaction['destinationType'] = _partyType(value);
    _warnIfWrongCurrency(value);
    _dropForbiddenCommission();
    _syncCurrency();
    notifyListeners();
  }

  @override
  void setCategory(Rec category) {
    _transaction['category'] = category;
    notifyListeners();
  }

  @override
  void setDescription(String value) {
    _transaction['description'] = value;
    notifyListeners();
  }

  @override
  void setDate(String value) {
    _transaction['date'] = value;
    notifyListeners();
  }

  /// RTL: right goes back a day, left goes forward.
  @override
  void shiftDate(int days) {
    final parts = date.split('/').map(int.parse).toList();
    final next = addDaysToJalaali((jy: parts[0], jm: parts[1], jd: parts[2]), days);
    setDate('${next.jy}/${next.jm}/${next.jd}');
  }

  static String _normalizeDigits(String raw) => persianToEnglishDigits(removeCommas(raw) ?? '');
  static final RegExp _allowedAmount = RegExp(r'^(?!0)[0-9]*$');

  /// validateNumberInput: digits only, no leading zero, at most 12. A rejected
  /// value is put back by the input, which shows the model.
  @override
  void inputAmount(String raw) {
    final value = _normalizeDigits(raw);
    if (_allowedAmount.hasMatch(value) && value.length <= 12) {
      _setAmount(formatNumberWithCommas(value));
    }
    notifyListeners();
  }

  void _setAmount(String value) {
    if (value == amount) return;
    _transaction['amount'] = value;
    if (value.isEmpty) {
      _commissionAmount = '';
      _emitCommission();
      return;
    }
    if (_hasCommission) _setDefaultCommission();
    _emitCommission();
  }

  @override
  void setCommissionAmount(String raw) {
    final value = _normalizeDigits(raw);
    if (_allowedAmount.hasMatch(value) && value.length <= 12) {
      _commissionAmount = formatNumberWithCommas(value);
      _emitCommission();
    }
    notifyListeners();
  }

  @override
  void setHasCommission(bool value) {
    if (value == _hasCommission) return;
    _hasCommission = value;
    if (value && _commissionAmount.isEmpty) _setDefaultCommission();
    _emitCommission();
    notifyListeners();
  }

  @override
  void selectCurrency(String name) {
    _userSelectedCurrency = name;
    _syncCurrency();
    notifyListeners();
  }

  // ---------- main.component computed ----------

  static String _partyType(Rec? party) => isContactParty(party) ? 'contact' : (party != null ? 'wallet' : '');

  bool get isContactResource => type != 'transfer' && isContactParty(resource);
  bool get isTransferFromContact => type == 'transfer' && isContactParty(resource);

  /// Picked by the user when no wallet sets it: a contact resource with no
  /// wallet destination (also a transfer between two contacts).
  @override
  bool get canPickCurrency =>
      !_isForced &&
      isContactParty(resource) &&
      !(type == 'transfer' && destination != null && !isContactParty(destination));

  /// The displayed/used currency.
  @override
  String get currency {
    final res = resource;
    final dest = destination;
    // Rule 0: a forced currency, also before a wallet is picked. Toman or
    // rial shows as the main one until a wallet is picked, then as its unit
    if (_isForced) {
      final wallet = res != null && !isContactParty(res) ? res : dest;
      return getShownForcedCurrency(
            forceCurrency,
            wallet != null && !isContactParty(wallet) ? wallet : null,
            _defaults.mainCurrency.mainCurrency?['name'],
          ) ??
          '';
    }
    // Rule 1: wallet resource → use its currency
    if (res != null && !isContactParty(res)) return '${res['currency'] ?? ''}';
    // Rule 2: contact resource + wallet destination → use destination currency
    if (isContactParty(res) && dest != null && !isContactParty(dest)) return '${dest['currency'] ?? ''}';
    // Rule 3: contact resource, no wallet destination → user-selected
    if (isContactParty(res)) return _userSelectedCurrency;
    return '';
  }

  /// The currency the amount is typed in: the main one of toman and rial for
  /// a wallet in the other (buildPayload converts it to the wallet's unit);
  /// the model keeps the wallet's own currency.
  @override
  String get shownCurrency => _defaults.mainCurrency.shownUnitOf(currency);

  @override
  bool get canHaveCommission =>
      (type == 'expense' || type == 'transfer') &&
      // what a service charges comes from its installments
      !isCreditPurchase &&
      !isTransferFromContact &&
      !isContactResource;

  @override
  bool get canSave {
    if (amount.isEmpty || resource == null) return false;
    return type == 'transfer' ? destination != null : jsTruthy(category);
  }


  /// Picking a contact records a debt / claim instead of a wallet change.
  @override
  String get debtHint {
    if (type == 'transfer' || _transaction['resourceType'] != 'contact') return '';
    return 'ثبت ${type == 'expense' ? 'بدهی به' : 'طلب از'} ${resource?['name']}';
  }


  // ---------- watcher steps ----------

  // Reset commission when contact-based scenarios that forbid it become active
  bool _forbidden = false;
  void _dropForbiddenCommission() {
    final forbidden = isTransferFromContact || isContactResource;
    if (forbidden && !_forbidden) {
      _hasCommission = false;
      _commissionAmount = '';
      _emitCommission();
    }
    _forbidden = forbidden;
  }

  void _emitCommission() {
    _transaction['hasCommission'] = _hasCommission;
    _transaction['commissionAmount'] = _commissionAmount;
  }

  // the fee of the picked transfer type for the current amount
  void _setDefaultCommission() {
    final value = jsNumber(removeCommas(amount));
    if (!(value > 0)) return;
    final fee = calculateTransferFee(commissionType, value, shownCurrency);
    if (fee > 0) _commissionAmount = formatNumberWithCommas('$fee');
  }

  /// Keeps transaction.currency on the computed one; a change converts a
  /// settlement's amount. A settlement shows in the unit the amount is typed
  /// in: a rial one is a tenth in toman.
  void _syncCurrency() {
    final next = currency;
    if (next == _transaction['currency']) return;
    _transaction['currency'] = next;
    final settlement = _settlement;
    if (settlement == null || next.isEmpty) return;

    final converted = (_defaults.mainCurrency.convertToCurrency(
                  jsNumber(settlement['amount']),
                  settlement['currency'],
                  _defaults.mainCurrency.shownUnitOf(next),
                ) *
                100)
            .round() /
        100;
    final convertedText = '${jsNum(converted)}';

    if (amount == _settlementAmount) {
      _settlementAmount = formatNumberWithCommas(convertedText);
      _setAmount(_settlementAmount!);
    }

    // With no wallet on either side the currency is the user's pick (a
    // contact paying us): the wallets offered follow it. A wallet's own
    // currency can't be changed, so then the settlement stays.
    final res = resource;
    final dest = destination;
    bool isWallet(Rec? e) => e != null && !isContactParty(e);
    if (!isWallet(res) && !isWallet(dest)) {
      _settlement = {'amount': convertedText, 'currency': _defaults.mainCurrency.shownUnitOf(next)};
    }
  }

  // ---------- save ----------

  /// What a purchase on a credit wallet is saved with, null for anything else.
  CreditPurchaseFields? creditPurchaseFields() {
    if (!isCreditPurchase || repayment == null) return null;
    final main = _defaults.mainCurrency;
    final walletUnit = _transaction['currency'];
    return getCreditPurchaseFields(
      _transaction,
      repayment!,
      (value) => jsNum(jsRound(main.convertToCurrency(value, main.shownUnitOf(walletUnit), walletUnit) * 100) / 100),
    );
  }

  /// The payload the store gets.
  Rec buildPayload() {
    String? infer(Rec? selection) => selection == null ? null : (isContactParty(selection) ? 'contact' : 'wallet');
    // typed in the main one of toman and rial, saved in the wallet's own unit
    final main = _defaults.mainCurrency;
    final walletUnit = _transaction['currency'];
    final typedUnit = main.shownUnitOf(walletUnit);
    Object? toWalletUnit(Object? value) => main.convertTypedAmount(value, typedUnit, walletUnit);
    return {
      ..._transaction,
      'amount': toWalletUnit(_transaction['amount']),
      'commissionAmount': toWalletUnit(_transaction['commissionAmount']),
      'resourceType': infer(resource) ?? 'wallet',
      'destinationType': infer(destination),
    };
  }

  void setLoading({bool? loading, bool? complete}) {
    if (loading != null) buttonLoading = loading;
    if (complete != null) isLoadingComplete = complete;
    notifyListeners();
  }
}
