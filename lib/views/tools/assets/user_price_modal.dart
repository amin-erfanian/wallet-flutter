// Port of views/tools/assets/user-price-modal.vue: the unit price a deal was
// made at, when it isn't the market's. Completes with the price in toman, a
// null price for the market's, or null when dismissed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_text_input_new.dart';
import '../../../components/shared/form_fields.dart' show sheetKeyboardInset;
import '../../../composables/use_main_currency.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';

typedef UserPrice = ({num? price});

/// [marketPrice] is shown under the field and [currentPrice] is what it
/// starts with, both in the main currency.
Future<UserPrice?> showUserPriceModal(BuildContext context, {required num marketPrice, required num currentPrice}) =>
    showPoolatoSheet<UserPrice>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => UserPriceModal(marketPrice: marketPrice, currentPrice: currentPrice),
    );

/// A typed decimal number with its commas, or null when it isn't one
/// (validateNumberInput). Persian digits are fine.
String? typedDecimal(String raw, {required int maxLength, required int decimals}) {
  final value = persianToEnglishDigits(removeCommas(raw)!);
  // Allow decimals and numbers starting with 0 (like 0.5)
  if (!RegExp(r'^[0-9]*\.?[0-9]*$').hasMatch(value) || value.length > maxLength) return null;
  return formatNumberWithCommas(value, decimals);
}

class UserPriceModal extends ConsumerStatefulWidget {
  const UserPriceModal({super.key, required this.marketPrice, required this.currentPrice});

  final num marketPrice;
  final num currentPrice;

  @override
  ConsumerState<UserPriceModal> createState() => _UserPriceModalState();
}

class _UserPriceModalState extends ConsumerState<UserPriceModal> {
  late String _price =
      jsTruthy(widget.currentPrice) ? formatNumberWithCommas(jsNumberToString(widget.currentPrice), 6) : '';

  void _submit() {
    if (_price.isEmpty) return;
    final main = ref.read(mainCurrencyProvider);
    final typed = jsNumber(removeCommas(_price));
    Navigator.of(context).pop<UserPrice>(
        (price: main.convertToCurrency(typed.isNaN ? 0 : jsNum(typed), main.mainCurrency?['name'], 'تومان')));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final currency = '${ref.watch(mainCurrencyProvider).mainCurrency?['name'] ?? ''}';
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(space(5), space(3), space(5), space(6) + sheetKeyboardInset(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('قیمت هر واحد', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(4)),
          BaseTextInputNew(
            name: 'unitPrice',
            label: 'قیمت در لحظه خرید یا فروش',
            placeholder: '0',
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            value: _price,
            onChanged: (raw) {
              final typed = typedDecimal(raw, maxLength: 15, decimals: 6);
              if (typed != null) setState(() => _price = typed);
            },
            onSubmitted: (_) => _submit(),
            append: Text(currency, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
            hint: jsTruthy(widget.marketPrice)
                ? 'قیمت فعلی بازار: ${formatUnitPrice(widget.marketPrice)} $currency'
                : '',
          ),
          SizedBox(height: space(4)),
          BaseButton(
            key: const ValueKey('unit-price-submit'),
            isBlock: true,
            disabled: _price.isEmpty,
            onPressed: _submit,
            child: const Text('ثبت قیمت'),
          ),
          SizedBox(height: space(2)),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey('unit-price-market'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop<UserPrice>((price: null)),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text(
                    'استفاده از قیمت بازار',
                    style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
