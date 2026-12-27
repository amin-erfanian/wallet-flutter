// Ports of views/tools/assets/custom-asset-value-form.vue and the two sheets
// around it, create-asset-value.vue and edit-asset-value.vue: a custom
// asset's name and today's value. The price is typed in the main currency and
// saved in toman.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_text_input_new.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../components/shared/form_fields.dart' show sheetKeyboardInset;
import '../../../composables/use_main_currency.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';

/// create-asset-value.vue
Future<void> showCreateAssetValue(BuildContext context) => _showForm(context, null);

/// edit-asset-value.vue
Future<void> showEditAssetValue(BuildContext context, Rec customValue) => _showForm(context, customValue);

Future<void> _showForm(BuildContext context, Rec? customValue) => showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => CustomAssetValueForm(customValue: customValue),
    );

class CustomAssetValueForm extends ConsumerStatefulWidget {
  const CustomAssetValueForm({super.key, this.customValue});

  /// When given, the form edits it instead of adding one
  final Rec? customValue;

  @override
  ConsumerState<CustomAssetValueForm> createState() => _CustomAssetValueFormState();
}

class _CustomAssetValueFormState extends ConsumerState<CustomAssetValueForm> {
  bool get _isEditing => widget.customValue != null;

  late String _name = '${widget.customValue?['name'] ?? ''}';

  // digits only, in the main currency
  late String _price = _savedPrice();

  bool _isSaving = false;
  bool _isSaveComplete = false;

  String _savedPrice() {
    final saved = widget.customValue?['priceInIRT'];
    if (saved == null || saved == '') return '';
    return jsNumberToString(
        jsRound(ref.read(mainCurrencyProvider).convertToMainCurrency(assetNumber(saved), 'تومان')));
  }

  bool get _canSubmit => _name.trim().isNotEmpty && _price.isNotEmpty;

  void _setPrice(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw)!).replaceAll(RegExp('[^0-9]'), '');
    // empty, "0", or a number not starting with 0; at most 15 digits
    if (RegExp(r'^(0|[1-9]\d*|)$').hasMatch(value) && value.length <= 15) setState(() => _price = value);
  }

  Future<void> _submit() async {
    if (!_canSubmit || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final main = ref.read(mainCurrencyProvider);
    final store = ref.read(assetsProvider.notifier);
    try {
      final value = <String, dynamic>{
        ...?widget.customValue,
        'name': _name.trim(),
        'priceInIRT': main.convertToCurrency(jsNum(jsNumber(_price)), main.mainCurrency?['name'], 'تومان'),
      };
      if (_isEditing) {
        await store.editCustomAssetValue(value);
      } else {
        await store.createCustomAssetValue(value);
      }
      if (!mounted) return;
      setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(space(5), space(5), space(5), space(6) + sheetKeyboardInset(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(4),
        children: [
          Text(
            _isEditing ? 'ویرایش دارایی دلخواه' : 'افزودن دارایی دلخواه',
            style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
          ),
          BaseTextInputNew(
            name: 'customAssetName',
            label: 'نام دارایی',
            required: true,
            placeholder: 'مثلاً زمین، ملک، خودرو',
            value: _name,
            onChanged: (value) => setState(() => _name = value),
          ),
          BaseTextInputNew(
            name: 'customAssetPrice',
            label: 'ارزش روز هر واحد',
            required: true,
            placeholder: '0',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            value: formatNumberWithCommas(_price),
            onChanged: _setPrice,
            append: Text('${main.mainCurrency?['name'] ?? ''}',
                style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
            hint: 'در دارایی‌ها، ارزش این نوع با همین قیمت حساب می‌شود.',
          ),
          BaseButton(
            key: const ValueKey('custom-asset-submit'),
            isBlock: true,
            isLoading: _isSaving,
            disabled: !_canSubmit,
            loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
            onPressed: _submit,
            child: Text(_isEditing ? 'ذخیره تغییرات' : 'افزودن دارایی'),
          ),
        ],
      ),
    );
  }
}
