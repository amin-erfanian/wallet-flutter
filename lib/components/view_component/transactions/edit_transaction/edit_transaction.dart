// Port of components/view-component/transactions/edit-transaction/
// edit-transaction.vue + edit-main.component.vue: the add form's layout
// ([TransactionForm]) for a saved (populated) transaction, with an edit and
// a delete button. Opened from a transaction in the lists.
// Its watchers differ from the add form's (kept as they are):
//  * a changed type only drops a category of another type (no default is
//    picked), a transfer gets the transfer category, leaving one drops the
//    destination;
//  * the currency is the wallet side's, else the saved one (no picking);
//  * a commission is only filled in when empty (an edited one is kept);
//  * edit/delete errors are only logged (the store has shown them);
//  * a forced currency (1.25) is shown whatever is picked, and a wallet in
//    another currency is refused with a message.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../plugins/toast/toast.dart';
import '../../../../stores/resource/resource_notifier.dart';
import '../../../../stores/shared/shared_notifier.dart';
import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../utilities/credit_repayment_utilities.dart';
import '../../../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../../utilities/transaction_currency_utilities.dart';
import '../../../../utilities/transfer_fee_utilities.dart';
import '../../../../views/add_transaction/transaction_form.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/resource_bottom_sheet_component.dart' show isContactParty;

/// Opens the edit sheet for [transaction] (as listed: resource, destination
/// and category populated).
/// [forceCurrency]: only wallets in this currency can be used (an
/// installment's transaction in its loan's currency); null allows any.
Future<void> showEditTransaction(BuildContext context, Map<String, dynamic> transaction, {String? forceCurrency}) {
  return showPoolatoSheet<void>(
    context,
    size: const SheetSize.full(),
    isRounded: false,
    hasHandle: false,
    swipeToDismiss: false,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => EditTransaction(transaction: transaction, forceCurrency: forceCurrency),
  );
}

class EditTransactionController extends TransactionFormModel {
  EditTransactionController(Rec transaction,
      {required String commissionType, this.forceCurrency, MainCurrency? currencies, Rec? downPaymentSource})
      : _model = {...transaction},
        // ignore: prefer_initializing_formals
        _commissionType = commissionType,
        _currencies = currencies ?? const MainCurrency(mainCurrency: null) {
    // stored in its wallet's unit (balances add it as it is), shown and
    // typed in the main one when that's the other one of toman and rial
    final unit = _model['currency'];
    final shown = _currencies.shownUnitOf(unit);
    repayment = toRepayment(transaction, downPaymentSource, (value) => _convertAmount(value, unit, shown));
    _model['amount'] = _currencies.convertTypedAmount(_model['amount'], unit, shown);
    _model['commissionAmount'] = _currencies.convertTypedAmount(_model['commissionAmount'], unit, shown);
    // the amount watcher (immediate): shown with commas
    _model['amount'] = formatNumberWithCommas(_model['amount']);
    _typeChanged(null);
    _forbidden = _isTransferFromContact || _isContactResource;
  }

  final Rec _model;
  String _commissionType;
  final MainCurrency _currencies;

  /// The only currency the transaction may have; null allows any.
  final String? forceCurrency;

  bool editLoading = false;
  bool removeLoading = false;
  bool isLoadingComplete = false;

  num _convertAmount(num value, Object? from, Object? to) =>
      jsNum(jsRound(_currencies.convertToCurrency(value, from, to) * 100) / 100);

  @override
  Object? get transactionId => _model['id'];

  /// What a purchase on a credit wallet is saved with, null for anything else.
  CreditPurchaseFields? creditPurchaseFields() {
    if (!isCreditPurchase || repayment == null) return null;
    final unit = _storedUnit;
    return getCreditPurchaseFields(
        _model, repayment!, (value) => _convertAmount(value, _currencies.shownUnitOf(unit), unit));
  }

  /// The edited transaction as it's shown (amounts in the shown unit).
  Rec get model => _model;

  // the unit of the wallet it now belongs to (storedUnitOf)
  Object? get _storedUnit {
    for (final v in [resource?['currency'], destination?['currency'], _model['currency']]) {
      if (jsTruthy(v)) return v;
    }
    return null;
  }

  /// The edited transaction as the store gets it: back in the unit of the
  /// wallet it now belongs to (toStored).
  Rec get storedModel {
    final unit = _storedUnit;
    final shown = _currencies.shownUnitOf(unit);
    return {
      ..._model,
      'currency': unit,
      'amount': _currencies.convertTypedAmount(_model['amount'], shown, unit),
      'commissionAmount': _currencies.convertTypedAmount(_model['commissionAmount'], shown, unit),
    };
  }

  @override
  String get type => '${_model['type']}';
  @override
  String get amount => '${_model['amount'] ?? ''}';
  @override
  Rec? get resource => _model['resource'] is Map ? Map<String, dynamic>.from(_model['resource'] as Map) : null;
  @override
  Rec? get destination =>
      _model['destination'] is Map ? Map<String, dynamic>.from(_model['destination'] as Map) : null;
  @override
  Object? get category => _model['category'];
  @override
  String get description => '${_model['description'] ?? ''}';
  @override
  String get date => '${_model['date']}';
  @override
  bool get hasCommission => jsTruthy(_model['hasCommission']);
  @override
  String get commissionAmount => '${_model['commissionAmount'] ?? ''}';
  @override
  String get commissionType => _commissionType;

  bool get _isTransferFromContact => type == 'transfer' && isContactParty(resource);

  // an income or expense with a contact records a debt / claim
  bool get _isContactResource => type != 'transfer' && isContactParty(resource);

  // as in the add form, no commission when a contact pays, and a credit
  // purchase's comes from its installments
  @override
  bool get canHaveCommission =>
      (type == 'expense' && !_isContactResource && !isCreditPurchase) || (type == 'transfer' && !_isTransferFromContact);

  @override
  bool get canPickCurrency => false;

  /// A wallet side's currency (contacts have none), else the transaction's
  /// own, picked when it was added (a transfer between two contacts).
  // a forced toman or rial follows the picked wallet's unit (it's saved in
  // it), the main one of the two before one is picked
  String get _storedCurrency {
    if (jsTruthy(forceCurrency)) {
      final res = resource;
      return getShownForcedCurrency(
            forceCurrency,
            jsTruthy(res?['currency']) ? res : destination,
            _currencies.mainCurrency?['name'],
          ) ??
          '';
    }
    for (final v in [resource?['currency'], destination?['currency'], _model['currency']]) {
      if (jsTruthy(v)) return '$v';
    }
    return '';
  }

  // shown (and typed) in the main unit when it's the other one of toman and
  // rial: the sheet converts it back to the stored unit on save
  @override
  String get currency => _currencies.shownUnitOf(_storedCurrency);

  @override
  String get debtHint {
    if (!_isContactResource) return '';
    return 'ثبت ${type == 'expense' ? 'بدهی به' : 'طلب از'} ${resource?['name']}';
  }

  @override
  bool get canSave {
    if (amount.isEmpty || resource == null) return false;
    return type == 'transfer' ? destination != null : jsTruthy(category);
  }

  // ---------- watchers ----------

  void _typeChanged(String? oldType) {
    final newType = type;
    final cat = category;
    if (newType != 'transfer' && (cat is! Map || cat['type'] != newType)) _model['category'] = null;
    if (newType != 'expense' && newType != 'transfer') {
      _model['hasCommission'] = false;
      _model['commissionAmount'] = '';
    }
    if (oldType == null || oldType == newType) return;
    // credit is only for buying
    if (newType != 'expense' && isCreditWallet(_model['resource'])) _model['resource'] = null;
    if (newType == 'transfer') _model['category'] = 'transfer';
    if (oldType == 'transfer' && newType != 'transfer') _model['destination'] = null;
  }

  // picking a contact drops a commission set for a wallet
  bool _forbidden = false;
  void _contactChanged() {
    final forbidden = _isTransferFromContact || _isContactResource;
    if (forbidden && !_forbidden) {
      _model['hasCommission'] = false;
      _model['commissionAmount'] = '';
    }
    _forbidden = forbidden;
  }

  // the fee of the picked transfer type for the current amount
  void _setDefaultCommission() {
    final value = jsNumber(removeCommas(amount));
    if (!(value > 0)) return;
    final fee = calculateTransferFee(_commissionType, value, currency.isEmpty ? 'تومان' : currency);
    if (fee > 0) _model['commissionAmount'] = formatNumberWithCommas('$fee');
  }

  void commissionTypeChanged(String commissionType) {
    if (commissionType == _commissionType) return;
    _commissionType = commissionType;
    if (hasCommission) _setDefaultCommission();
    notifyListeners();
  }

  // ---------- setters ----------

  @override
  void setType(String newType) {
    final oldType = type;
    if (newType == oldType) return;
    _model['type'] = newType;
    _typeChanged(oldType);
    _contactChanged();
    notifyListeners();
  }

  static final RegExp _allowed = RegExp(r'^(?!0)[0-9]*$');
  static String? _accept(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    return _allowed.hasMatch(value) && value.length <= 12 ? formatNumberWithCommas(value) : null;
  }

  @override
  void inputAmount(String raw) {
    final value = _accept(raw);
    if (value != null && value != amount) {
      _model['amount'] = value;
      if (value.isEmpty) {
        if (hasCommission) _model['commissionAmount'] = '';
      } else if (hasCommission && commissionAmount.isEmpty) {
        _setDefaultCommission();
      }
    }
    notifyListeners();
  }

  // Both sides may be contacts, never the same wallet or contact
  @override
  void setResource(Rec? value) {
    if (destination?['id'] != null && destination?['id'] == value?['id']) _model['destination'] = null;
    _model['resource'] = value;
    _warnIfWrongCurrency(value);
    _contactChanged();
    notifyListeners();
  }

  void _warnIfWrongCurrency(Rec? resource) {
    final error = getWalletCurrencyError(resource, forceCurrency);
    if (error.isNotEmpty) toast.error(error);
  }

  /// Why the transaction can't be saved with the forced currency, or ''.
  String get currencyError => getTransactionCurrencyError(_model, forceCurrency);

  @override
  void setDestination(Rec? value) {
    if (resource?['id'] != null && resource?['id'] == value?['id']) _model['resource'] = null;
    _model['destination'] = value;
    _warnIfWrongCurrency(value);
    _contactChanged();
    notifyListeners();
  }

  @override
  void setCategory(Rec category) {
    _model['category'] = category;
    notifyListeners();
  }

  @override
  void setDescription(String value) {
    _model['description'] = value;
    notifyListeners();
  }

  @override
  void setDate(String value) {
    _model['date'] = value;
    notifyListeners();
  }

  @override
  void shiftDate(int days) {
    final parts = date.split('/').map(int.parse).toList();
    final next = addDaysToJalaali((jy: parts[0], jm: parts[1], jd: parts[2]), days);
    setDate('${next.jy}/${next.jm}/${next.jd}');
  }

  @override
  void setHasCommission(bool value) {
    _model['hasCommission'] = value;
    if (value && commissionAmount.isEmpty) _setDefaultCommission();
    notifyListeners();
  }

  // a rejected value is put back by the input, which shows the model
  @override
  void setCommissionAmount(String raw) {
    final value = _accept(raw);
    if (value != null) _model['commissionAmount'] = value;
    notifyListeners();
  }

  void setLoading({bool? edit, bool? remove, bool? complete}) {
    if (edit != null) editLoading = edit;
    if (remove != null) removeLoading = remove;
    if (complete != null) isLoadingComplete = complete;
    notifyListeners();
  }
}

class EditTransaction extends ConsumerStatefulWidget {
  const EditTransaction({super.key, required this.transaction, this.forceCurrency});

  final Map<String, dynamic> transaction;
  final String? forceCurrency;

  @override
  ConsumerState<EditTransaction> createState() => _EditTransactionState();
}

class _EditTransactionState extends ConsumerState<EditTransaction> {
  late final EditTransactionController _controller = EditTransactionController(
    widget.transaction,
    commissionType: ref.read(sharedProvider).commissionType,
    forceCurrency: widget.forceCurrency,
    currencies: ref.read(mainCurrencyProvider),
    downPaymentSource: _downPaymentSource(),
  );

  // the wallet a purchase's down payment was paid from
  Rec? _downPaymentSource() {
    final transfer =
        ref.read(transactionProvider.notifier).getDownPayments(widget.transaction['id']).firstOrNull;
    final source = transfer?['resource'];
    return source is Map ? Map<String, dynamic>.from(source) : null;
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_rebuild);
    _controller.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  Future<void> _run({required bool remove}) async {
    final c = _controller;
    if (c.editLoading || c.removeLoading) return;
    CreditPurchaseFields? purchase;
    if (!remove) {
      final currencyError = c.currencyError;
      if (currencyError.isNotEmpty) {
        toast.error(currencyError);
        return;
      }
      purchase = c.creditPurchaseFields();
      if (purchase?.error != null) {
        toast.error(purchase!.error!);
        return;
      }
    }
    c.setLoading(edit: remove ? null : true, remove: remove ? true : null);
    final store = ref.read(transactionProvider.notifier);
    final navigator = Navigator.of(context);
    final transfer = c.type == 'transfer';
    final old = widget.transaction;
    final wasPurchase = old['credit'] is Map && jsTruthy(old['credit']['kind']);
    final edited = {
      ...c.storedModel,
      ...?purchase?.fields,
      // one that's no longer bought on credit has no plan to pay back; a
      // transfer keeps the purchase it's the down payment of
      if (purchase == null && (wasPurchase || !transfer) && old['credit'] != null) 'credit': null,
    };
    try {
      if (remove) {
        await (transfer ? store.deleteTransfer(c.storedModel) : store.deleteTransaction(c.storedModel));
      } else if (transfer) {
        await store.editTransfer(edited, old);
        if (wasPurchase) await store.deleteDownPayments(edited['id']);
      } else if (purchase != null || wasPurchase) {
        await store.editCreditPurchase(edited, old, purchase?.source);
      } else {
        await store.editTransaction(edited, old);
      }
      c.setLoading(complete: true);
      await ref.read(resourceProvider.notifier).getResourceList();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) c.setLoading(edit: false, remove: false, complete: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sharedProvider, (_, next) => _controller.commissionTypeChanged(next.commissionType));
    final p = context.palette;
    final c = _controller;
    return TransactionForm(
      model: c,
      title: 'ویرایش تراکنش',
      onClose: _close,
      actions: Row(
        children: [
          Expanded(
            child: BaseButton(
              key: const ValueKey('edit-transaction-submit'),
              isBlock: true,
              isLoading: c.editLoading,
              disabled: !c.canSave,
              loading: LoadingCircleTick(isLoadingComplete: c.isLoadingComplete),
              onPressed: () => _run(remove: false),
              child: const Text('ویرایش تراکنش'),
            ),
          ),
          SizedBox(width: 12),
          Semantics(
            label: 'حذف تراکنش',
            child: BaseButton(
              key: const ValueKey('edit-transaction-delete'),
              icon: 'trash-bin',
              backgroundColor: p.error,
              isLoading: c.removeLoading,
              loading: LoadingCircleTick(isLoadingComplete: c.isLoadingComplete, color: Colors.white),
              onPressed: () => _run(remove: true),
            ),
          ),
        ],
      ),
    );
  }
}
