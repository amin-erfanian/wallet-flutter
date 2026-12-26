// Port of views/tools/resources/currencies-breakdown.vue (2.0 restyle): the
// wallets' balance per currency (≈ in the main one for the others), and all
// of it in the main currency.
import 'package:flutter/material.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../composables/use_main_currency.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';

typedef CurrencyBreakdownItem = ({Object? currency, num amount, num amountInMain, bool isMain});

const List<String> _rialToman = ['ریال', 'تومان'];

/// currencyBreakdownList of resources.vue and dashboard-view.vue: rial and
/// toman together first (in the main currency), then each foreign currency.
List<CurrencyBreakdownItem> currencyBreakdownListOf(Map<Object?, num> totalBalance, MainCurrency main) {
  final result = <CurrencyBreakdownItem>[];
  num rialTomanTotal = 0;
  for (final entry in totalBalance.entries) {
    if (_rialToman.contains(entry.key)) {
      rialTomanTotal += main.convertToMainCurrency(entry.value, entry.key);
    } else {
      result.add((
        currency: entry.key,
        amount: entry.value,
        amountInMain: main.convertToMainCurrency(entry.value, entry.key),
        isMain: false,
      ));
    }
  }
  if (rialTomanTotal > 0) {
    result.insert(0, (
      currency: main.mainCurrency?['name'],
      amount: rialTomanTotal,
      amountInMain: rialTomanTotal,
      isMain: true,
    ));
  }
  return result;
}

Future<void> showCurrenciesBreakdown(
  BuildContext context, {
  required List<CurrencyBreakdownItem> currencyBreakdownList,
  required String? mainCurrencyName,
}) {
  return showPoolatoSheet<void>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => CurrenciesBreakdown(list: currencyBreakdownList, mainCurrencyName: mainCurrencyName),
  );
}

class CurrenciesBreakdown extends StatelessWidget {
  const CurrenciesBreakdown({super.key, required this.list, required this.mainCurrencyName});

  /// { currency, amount, amountInMain, isMain }, the main currency first
  final List<CurrencyBreakdownItem> list;
  final String? mainCurrencyName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    num totalInMain = 0;
    for (final item in list) {
      totalInMain += item.amountInMain.isNaN ? 0 : item.amountInMain;
    }
    final amountStyle = PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface);

    Widget row({required Widget start, required Widget end, required bool last}) => Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: EdgeInsets.symmetric(vertical: space(2)),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: p['surface-outline-variant'])),
          ),
          child: Row(
            children: [
              Expanded(child: start),
              SizedBox(width: space(3)),
              end,
            ],
          ),
        );

    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('دارایی کیف پول‌ها به تفکیک ارز', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(4)),
          Container(
            padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: p['surface-container-lowest'],
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Column(
              children: [
                for (final item in list)
                  row(
                    last: false,
                    start: Text('${item.currency}', style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
                    end: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatNumberWithCommas(jsRound(item.amount)), softWrap: false, style: amountStyle),
                        if (!item.isMain) ...[
                          const SizedBox(height: 2),
                          Text(
                            '≈ ${formatNumberWithCommas(jsRound(item.amountInMain))} ${mainCurrencyName ?? ''}',
                            softWrap: false,
                            style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                row(
                  last: true,
                  start: Text(
                    'مجموع به ${mainCurrencyName ?? ''}',
                    style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurface, fontWeight: FontWeight.w700),
                  ),
                  end: Text(
                    formatNumberWithCommas(jsRound(totalInMain)),
                    key: const ValueKey('breakdown-total'),
                    softWrap: false,
                    style: amountStyle,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(1)),
            child: Text(
              'با نرخ فعلی ارزها محاسبه شده است.',
              style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant),
            ),
          ),
          SizedBox(height: space(4)),
          BaseButton(
            isBlock: true,
            variant: ButtonVariant.tonal,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }
}
