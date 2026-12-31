// The state of views/add-resource/add-credit-resource.vue: a credit wallet's
// form, amounts as typed (with commas, in the shown unit). With an existing
// wallet it edits it; its service can't change then.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../composables/use_main_currency.dart';
import '../../constants/credit_wallets.dart';
import '../../stores/resource/resource_notifier.dart';
import '../../stores/transaction/transaction_notifier.dart' show creditStatementsProvider;
import '../../utilities/credit_bill_utilities.dart';
import '../../utilities/credit_wallet_utilities.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';

// the presets are in toman; the limits are typed in the main unit
const String _presetCurrency = 'تومان';

/// One of the form's credits. [used] is for the monthly one, [counts] for
/// installments.
class CreditKindForm {
  CreditKindForm({this.isEnabled = false, this.limit = '', this.used = '', this.counts = const []});

  bool isEnabled;
  String limit;

  /// what's already owed
  String used;
  List<int> counts;
}

class CreditWalletForm extends ChangeNotifier {
  CreditWalletForm(this._main, {this.existingResource, List<Rec> wallets = const [], this.statement}) {
    currency = '${existingResource?['currency'] ?? _pickCurrency(wallets)}';
    if (existingResource != null) {
      _fillFromExisting();
    } else {
      _fill(creditProviders.first);
    }
  }

  factory CreditWalletForm.of(WidgetRef ref, {Rec? existingResource}) => CreditWalletForm(
        ref.read(mainCurrencyProvider),
        existingResource: existingResource,
        wallets: ref.read(sortedResourcesProvider),
        statement: existingResource == null ? null : ref.read(creditStatementsProvider)[existingResource['id']],
      );

  final MainCurrency _main;
  final Rec? existingResource;

  /// The edited wallet's.
  final CreditStatement? statement;

  bool get isEditing => existingResource != null;

  /// The wallet's own unit.
  late final String currency;
  String get shownCurrency => _main.shownUnitOf(currency);

  String providerKey = '';
  String name = '';

  /// When the monthly debt is due: [dueOnMonthStart], or [dueOnPurchaseDay]
  /// a month after [monthlyDate], which must then be picked.
  String monthlyDueOn = dueOnMonthStart;
  String monthlyDate = '';
  CreditKindForm monthly = CreditKindForm();
  CreditKindForm installment = CreditKindForm();

  // counts the user added stay on offer after they're unselected
  List<int> _addedCounts = [];

  bool isSaving = false;
  bool isSaved = false;

  /// By field: name, monthlyLimit, monthlyUsed, monthlyDate,
  /// installmentLimit, counts, kinds.
  final Map<String, String> _errors = {};
  String errorOf(String field) => _errors[field] ?? '';

  bool get isCustomProvider => providerKey == customCreditProviderKey;

  CreditKindForm kindForm(String kind) => kind == creditMonthly ? monthly : installment;

  // Paying the service is a transfer from another wallet, which must be in
  // the same unit: a new wallet takes the one of toman and rial most of them
  // are in
  String _pickCurrency(List<Rec> wallets) {
    final main = _main.shownUnitOf(_presetCurrency);
    final other = main == 'تومان' ? 'ریال' : 'تومان';
    int countOf(String unit) => wallets.where((r) => r['currency'] == unit).length;
    return countOf(other) > countOf(main) ? other : main;
  }

  String _toTyped(Object? amount, String unit) {
    final n = toAmountNumber(amount);
    return n == 0 ? '' : formatNumberWithCommas(_main.toMainUnit(n, unit).amount);
  }

  num _toStored(String typed) =>
      jsNum(jsRound(_main.convertToCurrency(toAmountNumber(typed), shownCurrency, currency) * 100) / 100);

  CreditKindForm _presetMonthly(CreditProvider provider) => CreditKindForm(
        isEnabled: provider.monthly.isEnabled,
        limit: _toTyped(provider.monthly.limit, _presetCurrency),
      );

  CreditKindForm _presetInstallment(CreditProvider provider) => CreditKindForm(
        isEnabled: provider.installment.isEnabled,
        limit: _toTyped(provider.installment.limit, _presetCurrency),
        counts: [...provider.installment.counts],
      );

  void _fill(CreditProvider provider) {
    providerKey = provider.key;
    name = provider.name;
    monthlyDueOn = dueOnMonthStart;
    monthlyDate = '';
    monthly = _presetMonthly(provider);
    installment = _presetInstallment(provider);
  }

  Map get _existingOpening {
    final credit = existingResource?['credit'];
    final opening = credit is Map ? credit['opening'] : null;
    return opening is Map ? opening : const {};
  }

  // when the wallet was added, which what was owed then is counted from
  late final String _openingDate = '${_existingOpening['date'] ?? getCurrentJalaaliDateTime()}';

  // a credit the wallet doesn't have shows its service's preset, switched off
  void _fillFromExisting() {
    final credit = existingResource!['credit'] as Map;
    final opening = _existingOpening;
    final provider = findCreditProvider(credit['providerKey']);
    _fill(provider);
    name = '${existingResource!['name'] ?? ''}';
    if (jsTruthy(opening['monthlyDate'])) {
      monthlyDueOn = dueOnPurchaseDay;
      monthlyDate = '${opening['monthlyDate']}';
    }

    final ownMonthly = credit[creditMonthly];
    monthly = ownMonthly is Map
        ? CreditKindForm(
            isEnabled: true,
            limit: _toTyped(ownMonthly['limit'], currency),
            used: _toTyped(opening['monthly'], currency),
          )
        : (_presetMonthly(provider)..isEnabled = false);

    final ownInstallment = credit[creditInstallment];
    installment = ownInstallment is Map
        ? CreditKindForm(
            isEnabled: true,
            limit: _toTyped(ownInstallment['limit'], currency),
            counts: [for (final count in ownInstallment['counts'] as List? ?? const []) creditInt(count)],
          )
        : (_presetInstallment(provider)..isEnabled = false);
  }

  List<int> get countOptions => {
        ...installmentCountOptions,
        ...installment.counts,
        ...findCreditProvider(providerKey).installment.counts,
        ..._addedCounts,
      }.toList()
        ..sort();

  /// Fills the form with the service's values; tapping the picked one again
  /// keeps what was typed.
  void selectProvider(CreditProvider provider) {
    if (provider.key == providerKey) return;
    _fill(provider);
    _addedCounts = [];
    _errors.clear();
    notifyListeners();
  }

  void setName(String value) {
    name = value;
    _errors.remove('name');
    notifyListeners();
  }

  void toggleKind(String kind, bool isEnabled) {
    kindForm(kind).isEnabled = isEnabled;
    _errors.remove('kinds');
    notifyListeners();
  }

  void _setAmount(String kind, String rawValue, void Function(String amount) set) {
    final amount = parseTypedAmount(rawValue);
    if (amount == null) return;
    set(amount);
    _errors
      ..remove('${kind}Limit')
      ..remove('${kind}Used');
    notifyListeners();
  }

  void setLimit(String kind, String rawValue) =>
      _setAmount(kind, rawValue, (amount) => kindForm(kind).limit = amount);

  void setMonthlyUsed(String rawValue) => _setAmount(creditMonthly, rawValue, (amount) => monthly.used = amount);

  bool get isDueOnPurchaseDay => monthlyDueOn == dueOnPurchaseDay;

  void setMonthlyDueOn(String dueOn) {
    monthlyDueOn = dueOn;
    _errors.remove('monthlyDate');
    notifyListeners();
  }

  void setMonthlyDate(String date) {
    monthlyDate = date;
    _errors.remove('monthlyDate');
    notifyListeners();
  }

  String get monthlyDueText {
    if (isDueOnPurchaseDay && monthlyDate.isEmpty) return 'سررسید پرداخت: یک ماه بعد از تاریخ خرید';
    final dueDate = getMonthlyDueDate(isDueOnPurchaseDay ? monthlyDate : _openingDate, monthlyDueOn);
    return 'سررسید پرداخت: ${formatDueDay(dueDate)}';
  }

  void toggleCount(int count) {
    final counts = installment.counts;
    installment.counts =
        counts.contains(count) ? [for (final c in counts) if (c != count) c] : ([...counts, count]..sort());
    _errors.remove('counts');
    notifyListeners();
  }

  /// A typed count of the user's own; an invalid one is left out.
  void addCount(String rawValue) {
    final count = creditInt(parseTypedAmount(rawValue));
    if (count == 0 || count > maxInstallmentCount) return;
    _addedCounts = [..._addedCounts, count];
    if (installment.counts.contains(count)) {
      notifyListeners();
    } else {
      toggleCount(count);
    }
  }

  // switching a credit off would leave what's owed on it without a limit
  bool _isStillOwed(String kind) =>
      isEditing && !kindForm(kind).isEnabled && (statement?.kinds[kind]?.used ?? 0) > 0;

  bool validate() {
    _errors.clear();
    for (final kind in creditKinds) {
      if (_isStillOwed(kind)) {
        _errors['kinds'] = 'این اعتبار هنوز بدهی دارد. اول آن را تسویه کنید، بعد خاموشش کنید.';
      }
    }
    if (monthly.isEnabled && monthly.used.isNotEmpty) {
      if (toAmountNumber(monthly.used) > toAmountNumber(monthly.limit)) {
        _errors['monthlyUsed'] = 'بیشتر از سقف اعتبار است.';
      }
      if (isDueOnPurchaseDay) {
        if (monthlyDate.isEmpty) {
          _errors['monthlyDate'] = 'تاریخ خرید را انتخاب کنید.';
        } else if (getDaysBetween(getCurrentJalaaliDateTime(), monthlyDate) > 0) {
          _errors['monthlyDate'] = 'تاریخ خرید نمی‌تواند در آینده باشد.';
        }
      }
    }
    if (isCustomProvider && name.trim().isEmpty) _errors['name'] = 'نام سرویس الزامی است.';
    if (!monthly.isEnabled && !installment.isEnabled) {
      _errors['kinds'] = 'حداقل یکی از اعتبارهای ماهانه یا اقساطی را فعال کنید.';
    }
    for (final kind in creditKinds) {
      final form = kindForm(kind);
      if (form.isEnabled && form.limit.isEmpty) _errors['${kind}Limit'] = 'سقف اعتبار الزامی است.';
    }
    if (installment.isEnabled && installment.counts.isEmpty) {
      _errors['counts'] = 'حداقل یک تعداد قسط را انتخاب کنید.';
    }
    notifyListeners();
    return _errors.isEmpty;
  }

  /// The wallet's `credit`, as it's stored.
  Rec buildCredit() {
    final isMonthlyOwed = monthly.isEnabled && monthly.used.isNotEmpty;
    return {
      'providerKey': providerKey,
      'monthly': monthly.isEnabled ? {'limit': _toStored(monthly.limit)} : null,
      'installment': installment.isEnabled
          ? {'limit': _toStored(installment.limit), 'counts': [...installment.counts]}
          : null,
      // what was owed when the wallet was added
      'opening': {
        'date': _openingDate,
        'monthly': isMonthlyOwed ? _toStored(monthly.used) : 0,
        // the purchase date it's due a month after; none: the next month's 1st
        'monthlyDate': isMonthlyOwed && isDueOnPurchaseDay ? monthlyDate : null,
        // can't be entered anymore; an older wallet keeps its own
        'installment': _existingOpening['installment'] ?? 0,
        'installmentsCount': _existingOpening['installmentsCount'] ?? 0,
      },
    };
  }

  /// The wallet to save: a new one, or the edited one.
  Rec buildResource() {
    final credit = buildCredit();
    if (isEditing) return {...existingResource!, 'name': name.trim(), 'credit': credit};
    return {
      'name': name.trim(),
      'type': 'credit',
      'currency': currency,
      // what's owed, as a negative balance
      'currentBalance': 0 - getOpeningDebt(credit),
      'icon': creditWalletIcon,
      'color': creditWalletColor,
      'smsReadingEnabled': false,
      'smsPhoneNumbers': <String>[],
      'credit': credit,
    };
  }

  void setSaving({required bool saving, bool saved = false}) {
    isSaving = saving;
    isSaved = saved;
    notifyListeners();
  }
}
