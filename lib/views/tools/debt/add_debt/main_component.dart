// Port of views/tools/debt/add-debt/main.component.vue: a debt or claim
// written down with a contact, without money moving. The type tabs, the
// amount (tinted by the type) and currency, the contact (the transfer
// sheet's contact list), the day it happened (with a day back / forward; the
// settlement due dates are the contact's), and a note. Editing also offers
// deleting it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../components/common/base/base_bottom_sheet.dart';
import '../../../../components/common/base/base_button.dart';
import '../../../../components/common/base/base_icon.dart';
import '../../../../components/common/base/base_return_header.dart';
import '../../../../components/common/base/base_tab_switcher.dart';
import '../../../../components/general/date_picker.dart';
import '../../../../components/general/loading_circle_tick.dart';
import '../../../../components/shared/currencies_bottom_sheet_component.dart';
import '../../../../components/shared/resource_bottom_sheet_component.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';

const List<TabItem> _typeTabs = [
  (key: 'debt', label: 'بدهی'),
  (key: 'claim', label: 'طلب'),
];

/// The debt form page; the form Map is the caller's, changed through
/// [onChanged]: { type, amount, currency, resource (the contact), date,
/// description }.
class DebtFormPage extends StatefulWidget {
  const DebtFormPage({
    super.key,
    required this.debt,
    required this.onChanged,
    required this.onSave,
    required this.onClose,
    this.buttonLoading = false,
    this.isLoadingComplete = false,
    this.isEditing = false,
    this.onDelete,
    this.deleteLoading = false,
    this.isDeleteComplete = false,
  });

  final Map<String, dynamic> debt;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final VoidCallback onSave;
  final VoidCallback onClose;
  final bool buttonLoading;
  final bool isLoadingComplete;

  /// edits a saved debt or claim: its own title and button, and a delete
  final bool isEditing;
  final VoidCallback? onDelete;
  final bool deleteLoading;
  final bool isDeleteComplete;

  @override
  State<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends State<DebtFormPage> {
  late final TextEditingController _amount = TextEditingController(text: _shownAmount);
  late final TextEditingController _description = TextEditingController(text: '${widget.debt['description'] ?? ''}');

  String get _shownAmount => formatNumberWithCommas(widget.debt['amount'] ?? '');

  @override
  void didUpdateWidget(DebtFormPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shown = _shownAmount;
    if (_amount.text != shown) {
      _amount.value = TextEditingValue(text: shown, selection: TextSelection.collapsed(offset: shown.length));
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  void _set(String key, Object? value) => widget.onChanged({...widget.debt, key: value});

  bool get _isDebt => widget.debt['type'] == 'debt';

  // "بدهی به" or "طلب از" the contact
  String get _contactLabel => _isDebt ? 'بدهی به' : 'طلب از';

  // "بدهی" or "طلب", as the tab picked
  String get _typeName => _isDebt ? 'بدهی' : 'طلب';

  bool get _canSave => jsNumber(removeCommas(widget.debt['amount'])) > 0 && widget.debt['resource'] != null;

  void _validateNumberInput(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    if (RegExp(r'^(?!0)[0-9]*$').hasMatch(value) && value.length <= 12) {
      _set('amount', formatNumberWithCommas(value));
    } else {
      final shown = _shownAmount;
      _amount.value = TextEditingValue(text: shown, selection: TextSelection.collapsed(offset: shown.length));
    }
  }

  void _shiftDate(int days) {
    final p = '${widget.debt['date']}'.split('/').map((s) => int.tryParse(s) ?? 0).toList();
    final next = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
    _set('date', '${next.jy}/${next.jm}/${next.jd}');
  }

  Future<void> _openDatePicker() async {
    final picked = await showPoolatoSheet<String>(
      context,
      builder: (sheetContext) => DatePicker(
        value: '${widget.debt['date']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _set('date', picked);
  }

  // the same contact list as a transfer's
  Future<void> _openContactSheet() async {
    final picked = await showResourceBottomSheet(
      context,
      title: _contactLabel,
      types: const ['contact'],
      selectedResource: widget.debt['resource'] as Map<String, dynamic>?,
    );
    if (picked != null) _set('resource', picked);
  }

  Future<void> _openCurrency() async {
    final currency = await showCurrenciesBottomSheet(context);
    if (currency != null) _set('currency', currency['name']);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final inputText = PoolatoTypography.bodyMedium.copyWith(color: p['input-text']);
    final resource = widget.debt['resource'] as Map?;

    Widget fieldLabel(String text, {bool required = false}) => Text.rich(
          TextSpan(children: [
            TextSpan(text: text),
            if (required) TextSpan(text: ' *', style: TextStyle(color: p.error)),
          ]),
          style: label,
        );

    BoxDecoration box() => BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.r3x),
          border: Border.all(color: p['surface-outline-variant']),
        );

    Widget dayStep(int days) => Semantics(
          button: true,
          label: days < 0 ? 'روز قبل' : 'روز بعد',
          child: GestureDetector(
            onTap: () => _shiftDate(days),
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                  child: Transform.flip(flipX: days < 0, child: BaseIcon('chevron-left', size: 16, color: p.onSurface))),
            ),
          ),
        );

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseReturnHeader(
            title: widget.isEditing ? 'ویرایش بدهی و طلب' : 'افزودن بدهی و طلب',
            headerColor: p.surfaceContainer,
            onReturn: widget.onClose,
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(space(4), space(1), space(4), space(4)),
                  children: [
                    BaseTabSwitcher(
                      key: const ValueKey('debt-type'),
                      tabs: _typeTabs,
                      value: '${widget.debt['type']}',
                      onChanged: (v) => _set('type', v),
                    ),
                    SizedBox(height: space(4)),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
                      decoration: BoxDecoration(
                        color: _isDebt ? p['error-container'] : p['success-container'],
                        borderRadius: BorderRadius.circular(Radii.r3x),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('مبلغ', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                                SizedBox(height: space(1)),
                                TextField(
                                  key: const ValueKey('debt-amount'),
                                  controller: _amount,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [LengthLimitingTextInputFormatter(20)],
                                  onChanged: _validateNumberInput,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                      fontFamily: kFontFamily,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      height: 28 / 20,
                                      color: p.onSurface),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    isCollapsed: true,
                                    hintText: '0',
                                    hintStyle: TextStyle(
                                        fontFamily: kFontFamily,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        color: p.onSurfaceVariant),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: space(3)),
                          GestureDetector(
                            key: const ValueKey('debt-currency'),
                            onTap: _openCurrency,
                            child: Container(
                              height: 32,
                              constraints: const BoxConstraints(minWidth: 68),
                              padding: EdgeInsets.symmetric(horizontal: space(3)),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
                              child: Text('${widget.debt['currency'] ?? ''}',
                                  style: PoolatoTypography.bodyMedium
                                      .copyWith(fontWeight: FontWeight.w500, color: p.onSurface)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: space(4)),
                    fieldLabel(_contactLabel, required: true),
                    SizedBox(height: space(1.5)),
                    GestureDetector(
                      key: const ValueKey('debt-contact'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _openContactSheet,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
                        decoration: box(),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                jsTruthy(resource?['name']) ? '${resource!['name']}' : 'انتخاب مخاطب',
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: inputText.copyWith(color: resource == null ? p['input-placeholder'] : null),
                              ),
                            ),
                            SizedBox(width: space(1)),
                            // the contact list opens to the side
                            BaseIcon('chevron-left', size: 16, color: p.onSurface),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: space(4)),
                    // the day it happened; settlement due dates are the contact's
                    fieldLabel('تاریخ ثبت $_typeName', required: true),
                    SizedBox(height: space(1.5)),
                    Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
                      decoration: box(),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              key: const ValueKey('debt-date'),
                              behavior: HitTestBehavior.opaque,
                              onTap: _openDatePicker,
                              child: Row(
                                children: [
                                  BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                                  SizedBox(width: space(2)),
                                  Flexible(
                                      child: Text(formatJalaaliFullDate('${widget.debt['date']}'), style: inputText)),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(width: space(1)),
                          // RTL: right goes back a day, left goes forward
                          dayStep(-1),
                          SizedBox(width: space(1)),
                          dayStep(1),
                        ],
                      ),
                    ),
                    SizedBox(height: space(1.5)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: space(1)),
                      child: Text('سررسید $_typeName در صفحه مخاطب افزوده می‌شود.',
                          style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                    ),
                    SizedBox(height: space(4)),
                    fieldLabel('یادداشت'),
                    SizedBox(height: space(1.5)),
                    TextField(
                      key: const ValueKey('debt-description'),
                      controller: _description,
                      minLines: 2,
                      maxLines: 2,
                      onChanged: (v) => _set('description', v),
                      style: inputText,
                      decoration: InputDecoration(
                        hintText: 'مثلا بابت جابجایی کالا',
                        hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
                        contentPadding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(Radii.r3x),
                          borderSide: BorderSide(color: p['surface-outline-variant']),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(Radii.r3x),
                          borderSide: BorderSide(color: p.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // pinned under the fields
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Padding(
                padding: EdgeInsets.fromLTRB(space(4), space(3.5), space(4), space(5)),
                child: Row(
                  children: [
                    Expanded(
                      child: BaseButton(
                        key: const ValueKey('debt-submit'),
                        isBlock: true,
                        isLoading: widget.buttonLoading,
                        disabled: !_canSave,
                        loading: LoadingCircleTick(isLoadingComplete: widget.isLoadingComplete),
                        onPressed: widget.onSave,
                        prependIcon: widget.isEditing ? null : 'add',
                        child: Text(widget.isEditing ? 'ذخیره تغییرات' : (_isDebt ? 'افزودن بدهی' : 'افزودن طلب')),
                      ),
                    ),
                    if (widget.isEditing) ...[
                      SizedBox(width: space(3)),
                      Semantics(
                        button: true,
                        label: _isDebt ? 'حذف بدهی' : 'حذف طلب',
                        child: GestureDetector(
                          key: const ValueKey('debt-delete'),
                          onTap: widget.deleteLoading ? null : widget.onDelete,
                          child: Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                            child: widget.deleteLoading
                                ? LoadingCircleTick(isLoadingComplete: widget.isDeleteComplete)
                                : const BaseIcon('trash-bin', size: 24, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
