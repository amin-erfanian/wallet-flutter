// Ports of views/tools/assets/add-asset-transaction.vue and
// edit-asset-transaction.vue: a buy or sell of an asset: how much, of what
// (fixed once saved), at which unit price (the market's until changed by
// hand), when, and a note. Editing also offers deleting it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/date_picker.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../components/shared/form_fields.dart';
import '../../../composables/use_main_currency.dart';
import '../../../plugins/toast/toast.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import 'asset_selection.dart';
import 'user_price_modal.dart';

/// Adds a buy or sell of [asset]; without one, it's picked in the form.
Future<void> showAddAssetTransaction(BuildContext context, {required String title, Rec? asset}) =>
    _show(context, AssetTransactionForm(title: title, asset: asset));

Future<void> showEditAssetTransaction(BuildContext context, {required Rec asset, required Rec transaction}) =>
    _show(context, AssetTransactionForm(title: 'ویرایش تراکنش دارایی', asset: asset, transaction: transaction));

Future<void> _show(BuildContext context, Widget form) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => form,
    );

const List<TabItem> _typeTabs = [
  (key: 'buy', label: 'خرید'),
  (key: 'sell', label: 'فروش'),
];

class AssetTransactionForm extends ConsumerStatefulWidget {
  const AssetTransactionForm({super.key, required this.title, this.asset, this.transaction});

  final String title;

  /// the asset (with its rate's name, unit and price)
  final Rec? asset;

  /// When given, the form edits this buy or sell instead of adding one
  final Rec? transaction;

  @override
  ConsumerState<AssetTransactionForm> createState() => _AssetTransactionFormState();
}

class _AssetTransactionFormState extends ConsumerState<AssetTransactionForm> {
  Rec? get _saved => widget.transaction;
  bool get _isEditing => _saved != null;

  // picking copies only the key, name and price, so the unit isn't known
  // until the deal is saved, like the Vue form
  late Rec _asset = widget.asset ?? const {};
  late String _type = '${_saved?['type'] ?? 'buy'}';
  late String _date = jsTruthy(_saved?['date']) ? '${_saved!['date']}' : getCurrentJalaaliDateTime();

  // typed with commas
  late String _size =
      _saved?['size'] == null ? '' : formatNumberWithCommas(jsNumberToString(_saved!['size'] as Object), assetSizeDecimals);

  // the unit price set by hand, or the one the deal was saved with, in toman;
  // null for the market's
  late num? _unitPrice = _isEditing && assetNumber(_saved!['priceAt']) != 0 ? assetNumber(_saved!['priceAt']) : null;

  late final TextEditingController _sizeInput = TextEditingController(text: _size);
  late final TextEditingController _description =
      TextEditingController(text: '${_saved?['description'] ?? ''}');

  bool _isSaving = false;
  bool _isSaveComplete = false;
  bool _isDeleting = false;
  bool _isDeleteComplete = false;

  @override
  void dispose() {
    _sizeInput.dispose();
    _description.dispose();
    super.dispose();
  }

  num get _sizeValue => assetNumber(removeCommas(_size));
  num get _marketPrice => assetNumber(_asset['priceInIRT']);

  /// in toman. A new deal of an asset without a price has none
  num get _pricePerUnit => !_isEditing && _marketPrice == 0 ? 0 : _unitPrice ?? _marketPrice;

  // without a picked asset too: saving says what's missing
  bool get _canSubmit => _sizeValue > 0;

  void _setSize(String raw) {
    final typed = typedDecimal(raw, maxLength: 20, decimals: assetSizeDecimals);
    if (typed != null) setState(() => _size = typed);
    // shows the kept value when the typed one was refused
    if (_sizeInput.text != _size) {
      _sizeInput.value = TextEditingValue(text: _size, selection: TextSelection.collapsed(offset: _size.length));
    }
  }

  Future<void> _selectAsset() async {
    final picked = await showAssetSelection(context);
    if (picked == null || !mounted) return;
    setState(() {
      // a price set by hand is for the asset it was set for
      if (picked['key'] != _asset['key']) _unitPrice = null;
      _asset = {for (final field in ['key', 'name', 'priceInIRT']) field: picked[field]};
    });
  }

  Future<void> _openUserPrice() async {
    final main = ref.read(mainCurrencyProvider);
    final result = await showUserPriceModal(
      context,
      marketPrice: main.convertToMainCurrency(_marketPrice, 'تومان'),
      currentPrice: main.convertToMainCurrency(_pricePerUnit, 'تومان'),
    );
    if (result != null && mounted) {
      setState(() => _unitPrice = result.price ?? (_isEditing ? _marketPrice : null));
    }
  }

  Future<void> _openDatePicker() async {
    final picked = await showPoolatoSheet<String>(
      context,
      builder: (sheetContext) => DatePicker(
        value: _date,
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (!_canSubmit || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final store = ref.read(assetsProvider.notifier);
    try {
      final values = <String, dynamic>{
        'type': _type,
        'size': _sizeValue,
        'date': _date,
        // a deal saved without a price stays so until one is set
        'priceAt': _isEditing ? _unitPrice ?? _saved!['priceAt'] : _pricePerUnit,
        // an untouched missing note stays missing
        'description': _description.text.isEmpty && _isEditing && _saved!['description'] == null
            ? null
            : _description.text,
      };
      if (_isEditing) {
        await store.editAssetTransaction({..._saved!, ...values}, _saved!);
      } else {
        await store.addAssetTransaction({...values, 'assetValueKey': _asset['key']});
      }
      if (!mounted) return;
      setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
      // adding shows nothing, like the Vue form
      if (_isEditing) toast.error('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    if (_isDeleting) return;
    final store = ref.read(assetsProvider.notifier);
    final navigator = Navigator.of(context);
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: _type == 'sell' ? 'آیا نسبت به حذف این فروش اطمینان دارین؟' : 'آیا نسبت به حذف این خرید اطمینان دارین؟',
      hint: 'مقدار دارایی شما هم بر همین اساس به‌روز می‌شود.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (!confirmed || !mounted) return;
    setState(() => _isDeleting = true);
    try {
      // the saved size: the asset's count goes back by what was saved
      await store.deleteAssetTransaction({..._saved!});
      if (!mounted) return;
      setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      toast.error('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _isDeleteComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: sheetKeyboardInset(context)),
      child: Column(
        children: [
          BaseReturnHeader(
            title: widget.title,
            headerColor: p.surfaceContainer,
            onReturn: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(space(4), space(1), space(4), space(4)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: space(4),
                children: [
                  BaseTabSwitcher(tabs: _typeTabs, value: _type, onChanged: (type) => setState(() => _type = type)),
                  _amountBox(p),
                  LabeledField(label: 'نوع دارایی', required: !_isEditing, child: _assetBox(p)),
                  _summary(p),
                  LabeledField(
                    label: 'تاریخ',
                    required: true,
                    child: FormDateBox(
                      name: 'asset',
                      date: _date,
                      onOpen: _openDatePicker,
                      onChanged: (date) => setState(() => _date = date),
                    ),
                  ),
                  LabeledField(
                    label: 'یادداشت',
                    child: FormTextArea(
                      key: const ValueKey('asset-description'),
                      controller: _description,
                      placeholder: 'مثلاً خرید از صرافی',
                      rows: 2,
                      minHeight: 72,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // pinned under the fields
          Padding(
            padding: EdgeInsets.fromLTRB(space(4), space(3.5), space(4), space(5)),
            child: Row(
              spacing: space(3),
              children: [
                Expanded(
                  child: BaseButton(
                    key: const ValueKey('asset-submit'),
                    isBlock: true,
                    isLoading: _isSaving,
                    disabled: !_canSubmit,
                    loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                    onPressed: _submit,
                    child: Text(_isEditing
                        ? 'ذخیره تغییرات'
                        : _type == 'sell'
                            ? 'فروش دارایی'
                            : 'خرید دارایی'),
                  ),
                ),
                if (_isEditing)
                  FormDeleteButton(
                    key: const ValueKey('asset-delete'),
                    label: _type == 'sell' ? 'حذف فروش' : 'حذف خرید',
                    color: const Color(0xFF858585),
                    onTap: _delete,
                    isDeleting: _isDeleting,
                    isComplete: _isDeleteComplete,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // tinted by buying or selling
  Widget _amountBox(PoolatoColors p) {
    final style = TextStyle(
        fontFamily: kFontFamily, fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w700, color: p.onSurface);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.ease,
      padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.r3x),
        color: p[_type == 'sell' ? 'error-container' : 'success-container'],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: space(3),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: space(1),
              children: [
                Text('مقدار', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                TextField(
                  key: const ValueKey('asset-size'),
                  controller: _sizeInput,
                  onChanged: _setSize,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.right,
                  style: style,
                  decoration: InputDecoration.collapsed(
                    hintText: '0',
                    hintStyle: style.copyWith(color: p.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          Container(
            constraints: const BoxConstraints(maxWidth: 120),
            height: 32,
            padding: EdgeInsets.symmetric(horizontal: space(3)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
            child: Center(
              widthFactor: 1,
              child: Text(
                jsTruthy(_asset['unit']) ? '${_asset['unit']}' : 'واحد',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // a saved deal's asset stays as it is, and so does an asset page's
  Widget _assetBox(PoolatoColors p) {
    final name = jsTruthy(_asset['name']) ? '${_asset['name']}' : null;
    return Semantics(
      button: !_isEditing,
      child: GestureDetector(
        key: const ValueKey('asset-type'),
        behavior: HitTestBehavior.opaque,
        onTap: _isEditing || widget.asset != null ? null : _selectAsset,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
          decoration: _isEditing
              ? BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(Radii.r3x))
              : formBoxDecoration(p),
          child: Row(
            spacing: space(1),
            children: [
              Expanded(
                child: Text(
                  name ?? (_isEditing ? '-' : 'انتخاب نوع دارایی'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text']),
                ),
              ),
              if (!_isEditing) BaseIcon('chevron-left', size: 16, color: p.onSurface),
            ],
          ),
        ),
      ),
    );
  }

  // the price it's bought or sold at, and what the deal comes to
  Widget _summary(PoolatoColors p) {
    final main = ref.watch(mainCurrencyProvider);
    final currency = TextSpan(
      text: ' ${main.mainCurrency?['name'] ?? ''}',
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
    );
    final style = PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface);
    final dealValue = main.convertToMainCurrency(_pricePerUnit * _sizeValue, 'تومان');
    final hasPrice = _isEditing ? _pricePerUnit != 0 : _marketPrice != 0;

    Widget row(String label, Widget value, {bool isLast = false}) => Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(
            border: isLast ? null : Border(bottom: BorderSide(color: p['surface-outline-variant'])),
          ),
          child: Row(
            spacing: space(3),
            children: [
              Text(label, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  // a very large amount shrinks instead of running out
                  child: FittedBox(fit: BoxFit.scaleDown, child: value),
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3.5)),
      decoration: BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(Radii.r3x)),
      child: Column(
        children: [
          row(
            'قیمت هر واحد',
            !hasPrice
                ? Text('-', style: style)
                : Semantics(
                    button: true,
                    label: 'تغییر قیمت هر واحد',
                    child: GestureDetector(
                      key: const ValueKey('asset-unit-price'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _openUserPrice,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: space(1),
                        children: [
                          Text.rich(TextSpan(children: [
                            TextSpan(text: formatUnitPrice(main.convertToMainCurrency(_pricePerUnit, 'تومان'))),
                            currency,
                          ]), style: style),
                          BaseIcon('edit', size: 14, color: p.onSurfaceVariant),
                        ],
                      ),
                    ),
                  ),
          ),
          row(
            'ارزش معامله',
            Text.rich(
              dealValue == 0
                  ? const TextSpan(text: '-')
                  : TextSpan(children: [TextSpan(text: formatWholeAmount(dealValue)), currency]),
              key: const ValueKey('asset-deal-value'),
              style: style,
            ),
            isLast: true,
          ),
        ],
      ),
    );
  }
}
