// The form add-transaction/main.component.vue and
// transactions/edit-transaction/edit-main.component.vue share (the edit one
// is a copy of the add one): a full, square sheet on surface-container with
// the type tabs, an amount box tinted by the type (with its currency), the
// wallet/contact, the destination (transfer) or the category (+ the frequent
// ones), a note, the date (with day steps), the commission and the actions.
// Each pick opens its own sheet over the form. What differs (the watchers,
// the currency rules, the buttons) is the [TransactionFormModel]'s.
library;

export '../../index_db/simple_stores.dart' show Rec;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_sheet_header.dart';
import '../../components/common/base/base_tab_switcher.dart';
import '../../components/common/base/base_text_input_new.dart';
import '../../components/general/date_picker.dart';
import '../../components/shared/category_bottom_sheet_component.dart';
import '../../components/shared/commission_type_bottom_sheet_component.dart';
import '../../components/shared/currencies_bottom_sheet_component.dart';
import '../../components/shared/frequent_categories_component.dart';
import '../../components/shared/resource_bottom_sheet_component.dart';
import '../../components/view_component/add_transaction/credit_repayment_field.dart';
import '../../components/view_component/tools/credit/credit_provider_logo.dart';
import '../../constants/currencies.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../stores/shared/shared_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/credit_repayment_utilities.dart';
import '../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../utilities/get_formatted_date.dart';

/// What the form shows and how its inputs change it.
abstract class TransactionFormModel extends ChangeNotifier {
  String get type;
  String get amount;
  Rec? get resource;
  Rec? get destination;
  Object? get category;
  String get description;
  String get date;
  String get currency;

  /// The currency the amount is shown and typed in: the main one of toman
  /// and rial for a wallet in the other (converted back on save).
  String get shownCurrency => currency;
  bool get canPickCurrency;
  bool get canHaveCommission;
  bool get hasCommission;
  String get commissionAmount;
  String get commissionType;
  bool get canSave;
  String get debtHint;

  /// How a purchase on credit is paid back, kept by [CreditRepaymentField].
  CreditRepayment? repayment;

  bool get isCreditPurchase => type == 'expense' && isCreditWallet(resource);

  /// The purchase being edited.
  Object? get transactionId => null;

  /// The amount box's label.
  String get amountLabel => 'مبلغ';

  /// Credit wallets are offered: to buy with, or (for a transfer) to pay.
  bool get withCredit => true;

  /// only wallets in these currencies (settling a debt)
  List<String>? get walletCurrencies => null;

  String get fromExpression => type == 'income' ? 'به حساب' : 'از حساب';

  String get commissionTypeLabel => switch (commissionType) {
        'card' => 'کارت به کارت',
        'pol' => 'پل',
        'paya' => 'پایا',
        'satna' => 'ساتنا',
        _ => '',
      };

  void setType(String type);
  void inputAmount(String raw);
  void setResource(Rec? value);
  void setDestination(Rec? value);
  void setCategory(Rec category);
  void setDescription(String value);
  void setDate(String value);
  void shiftDate(int days);
  void setHasCommission(bool value);
  void setCommissionAmount(String raw);
  void selectCurrency(String name) {}
}

const List<TabItem> _typeTabs = [
  (key: 'expense', label: 'هزینه'),
  (key: 'income', label: 'درآمد'),
  (key: 'transfer', label: 'انتقال'),
];

class TransactionForm extends ConsumerStatefulWidget {
  const TransactionForm({
    super.key,
    required this.model,
    required this.title,
    required this.actions,
    required this.onClose,
  });

  final TransactionFormModel model;
  final String title;

  /// The button row at the bottom.
  final Widget actions;

  /// The back button, and managing categories.
  final VoidCallback onClose;

  @override
  ConsumerState<TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends ConsumerState<TransactionForm> {
  final _amountController = TextEditingController();
  final _amountFocus = FocusNode();

  TransactionFormModel get _m => widget.model;

  @override
  void initState() {
    super.initState();
    _amountController.text = _m.amount;
    _m.addListener(_rebuild);
    // the amount is what the user types (or changes) first: it takes the focus
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _amountFocus.requestFocus();
    });
  }

  void _rebuild() {
    if (!mounted) return;
    // the input shows the model: a rejected or reformatted value is put back
    if (_amountController.text != _m.amount) {
      _amountController.value = TextEditingValue(
        text: _m.amount,
        selection: TextSelection.collapsed(offset: _m.amount.length),
      );
    }
    setState(() {});
  }

  @override
  void dispose() {
    _m.removeListener(_rebuild);
    _amountController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _pickResource() async {
    final picked = await showResourceBottomSheet(
      context,
      title: _m.type == 'income' ? 'به حساب' : 'از حساب',
      types: const ['wallet', 'contact'],
      withCredit: _m.withCredit && _m.type == 'expense',
      walletCurrencies: _m.walletCurrencies,
      selectedResource: _m.resource,
    );
    if (picked != null) _m.setResource(picked);
  }

  Future<void> _pickDestination() async {
    final picked = await showResourceBottomSheet(
      context,
      title: 'به حساب',
      types: const ['wallet', 'contact'],
      withCredit: _m.withCredit,
      walletCurrencies: _m.walletCurrencies,
      selectedResource: _m.destination,
    );
    if (picked != null) _m.setDestination(picked);
  }

  Future<void> _pickCategory() async {
    final category = _m.category;
    final picked = await showCategoryBottomSheet(
      context,
      type: _m.type,
      selectedCategory: category is Map ? Map<String, dynamic>.from(category) : null,
      // managing categories closes the form too
      onManage: widget.onClose,
    );
    if (picked != null) _m.setCategory(picked);
  }

  Future<void> _pickDate() async {
    final p = context.palette;
    final picked = await showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) => DatePicker(
        title: 'تاریخ تراکنش',
        value: _m.date,
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _m.setDate(picked);
  }

  Future<void> _pickCurrency() async {
    if (!_m.canPickCurrency) return;
    final picked = await showCurrenciesBottomSheet(context);
    if (picked != null) _m.selectCurrency('${picked['name']}');
  }

  Future<void> _pickCommissionType() async {
    final picked = await showCommissionTypeBottomSheet(context, selectedType: _m.commissionType);
    if (picked != null) ref.read(sharedProvider.notifier).setCommissionType(picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = _m;
    final category = m.category;

    final fields = <Widget>[
      BaseTabSwitcher(tabs: _typeTabs, value: m.type, onChanged: m.setType),
      _amountBox(p),
      // read-only fields that open the selection sheets
      BaseTextInputNew(
        name: 'resource',
        readOnly: true,
        onTap: _pickResource,
        label: m.fromExpression,
        placeholder: 'انتخاب کنید',
        value: '${m.resource?['name'] ?? ''}',
        hint: m.debtHint,
        prepend: m.isCreditPurchase ? CreditProviderLogo.of(m.resource!, size: 24) : null,
        append: const _SelectChevron(),
        onChanged: (_) {},
      ),
      if (m.isCreditPurchase)
        CreditRepaymentField(
          key: ValueKey(m.resource!['id']),
          wallet: m.resource!,
          amount: m.amount,
          currency: m.shownCurrency,
          date: m.date,
          initial: m.repayment,
          transactionId: m.transactionId,
          onChanged: (repayment) => m.repayment = repayment,
        ),
      if (m.type == 'transfer')
        BaseTextInputNew(
          name: 'destination',
          readOnly: true,
          onTap: _pickDestination,
          label: 'به حساب',
          placeholder: 'انتخاب کنید',
          value: '${m.destination?['name'] ?? ''}',
          append: const _SelectChevron(),
          onChanged: (_) {},
        )
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BaseTextInputNew(
              name: 'category',
              readOnly: true,
              onTap: _pickCategory,
              label: 'دسته‌بندی',
              placeholder: 'انتخاب کنید',
              value: category is Map ? '${category['name'] ?? ''}' : '',
              append: const _SelectChevron(),
              onChanged: (_) {},
            ),
            SizedBox(height: space(2)),
            FrequentCategories(
              type: m.type,
              selectedCategory: category is Map ? Map<String, dynamic>.from(category) : null,
              onSelect: m.setCategory,
              inset: space(4),
            ),
          ],
        ),
      BaseTextInputNew(
        name: 'description',
        label: 'یادداشت',
        placeholder: 'خرید برای خونه ...',
        value: m.description,
        onChanged: m.setDescription,
      ),
      _dateField(p),
      if (m.canHaveCommission) ...[
        _commissionCheckbox(p),
        // the amount takes twice the type's width
        if (m.hasCommission) _commissionRow(p),
      ],
    ];

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          // sticky over the form, so it needs the same background
          BaseSheetHeader(title: widget.title, onBack: widget.onClose, backgroundColor: p.surfaceContainer),
          Expanded(
            child: CustomScrollView(
              // the fields, then the actions pushed to the bottom (margin-top:
              // auto); only the actions are measured, the tabs can't be
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < fields.length; i++) ...[
                          if (i > 0) SizedBox(height: space(5)),
                          fields[i],
                        ],
                      ],
                    ),
                  ),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(space(4), space(5), space(4), space(8)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        Padding(padding: EdgeInsets.only(top: space(4)), child: widget.actions),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // tinted by the transaction type (0.3s)
  Widget _amountBox(PoolatoColors p) {
    final m = _m;
    final tint = switch (m.type) {
      'income' => p['success-container'],
      'transfer' => p['info-container'],
      _ => p['error-container'],
    };
    final amountStyle = PoolatoTypography.vTitleLarge.copyWith(color: p.onSurface);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: const Cubic(0.25, 0.1, 0.25, 1.0),
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(Radii.r3x)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(m.amountLabel, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
          SizedBox(height: space(2)),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('input-amount'),
                  controller: _amountController,
                  focusNode: _amountFocus,
                  onChanged: m.inputAmount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  autocorrect: false,
                  enableSuggestions: false,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  style: amountStyle,
                  cursorColor: p.primary,
                  inputFormatters: [LengthLimitingTextInputFormatter(20)],
                  decoration: InputDecoration(
                    isDense: true,
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: amountStyle,
                  ),
                ),
              ),
              SizedBox(width: space(2)),
              _currencyBox(p),
            ],
          ),
        ],
      ),
    );
  }

  Widget _currencyBox(PoolatoColors p) {
    final m = _m;
    final currency = m.shownCurrency;
    String? flag;
    for (final item in currencies) {
      if (item['name'] == currency) flag = '${item['icon']}';
    }
    final box = Container(
      constraints: const BoxConstraints(minWidth: 72, minHeight: 32),
      padding: EdgeInsets.symmetric(horizontal: space(2), vertical: space(1.5)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r2x)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: currency.isEmpty ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          if (flag != null) ...[BaseIcon(flag, path: '/currencies', size: 20), SizedBox(width: space(1.5))],
          Text(currency.isEmpty ? '-' : currency, style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurface)),
          // arrow-left turned into a down chevron
          if (m.canPickCurrency) ...[
            SizedBox(width: space(1.5)),
            RotatedBox(quarterTurns: 3, child: BaseIcon('arrow-left', size: 14, color: p.onSurface)),
          ],
        ],
      ),
    );
    if (!m.canPickCurrency) return box;
    return Semantics(
      button: true,
      label: 'واحد پولی',
      child: GestureDetector(key: const ValueKey('transaction-currency'), onTap: _pickCurrency, child: box),
    );
  }

  // a label + box laid out like base-text-input-new
  Widget _dateField(PoolatoColors p) {
    final m = _m;
    Widget step(String label, int days, {bool flipped = false}) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: ValueKey('date-step-$days'),
            behavior: HitTestBehavior.opaque,
            onTap: () => m.shiftDate(days),
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                child: Transform.flip(flipX: flipped, child: BaseIcon('chevron-left', size: 16, color: p.onSurface)),
              ),
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('تاریخ', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
        SizedBox(height: space(1.5)),
        Container(
          padding: EdgeInsets.symmetric(horizontal: space(3), vertical: space(2)),
          decoration: BoxDecoration(
            border: Border.all(color: p['surface-outline-variant']),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  key: const ValueKey('transaction-date'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _pickDate,
                  child: Row(
                    children: [
                      BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                      SizedBox(width: space(2)),
                      Text(formatRelativeNumericDate(m.date),
                          style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text'])),
                    ],
                  ),
                ),
              ),
              SizedBox(width: space(1)),
              // RTL: right goes back a day (chevron-left mirrored, so both match)
              step('روز قبل', -1, flipped: true),
              SizedBox(width: space(1)),
              step('روز بعد', 1),
            ],
          ),
        ),
      ],
    );
  }

  Widget _commissionCheckbox(PoolatoColors p) {
    final m = _m;
    final checked = m.hasCommission;
    return Semantics(
      checked: checked,
      label: 'کارمزد دارد',
      child: GestureDetector(
        key: const ValueKey('has-commission'),
        behavior: HitTestBehavior.opaque,
        onTap: () => m.setHasCommission(!checked),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: checked ? p.primary : Colors.transparent,
                border: Border.all(color: checked ? p.primary : p.onSurfaceVariant, width: 1.5),
                borderRadius: BorderRadius.circular(Radii.r1x),
              ),
              child: checked ? BaseIcon('tick', size: 16, color: p.surfaceContainer) : null,
            ),
            SizedBox(width: space(2)),
            Text('کارمزد دارد', style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurface)),
          ],
        ),
      ),
    );
  }

  Widget _commissionRow(PoolatoColors p) {
    final m = _m;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: BaseTextInputNew(
            name: 'commission',
            label: 'مبلغ کارمزد',
            placeholder: 'مبلغ کارمزد',
            direction: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            value: m.commissionAmount,
            onChanged: m.setCommissionAmount,
            append: Text(m.shownCurrency, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
          ),
        ),
        SizedBox(width: space(3)),
        Expanded(
          child: BaseTextInputNew(
            name: 'commission-type',
            readOnly: true,
            onTap: _pickCommissionType,
            label: 'نوع انتقال',
            value: m.commissionTypeLabel,
            append: const _SelectChevron(),
            onChanged: (_) {},
          ),
        ),
      ],
    );
  }
}

/// arrow-left turned to point down (24px).
class _SelectChevron extends StatelessWidget {
  const _SelectChevron();

  @override
  Widget build(BuildContext context) =>
      RotatedBox(quarterTurns: 3, child: BaseIcon('arrow-left', size: 24, color: context.palette.onSurface));
}
