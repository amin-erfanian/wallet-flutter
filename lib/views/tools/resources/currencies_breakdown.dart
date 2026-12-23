// Port of views/tools/resources/currencies-breakdown.vue: the wallets' total
// per currency, the foreign ones with their main-currency value.
import 'package:flutter/material.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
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
    title: 'جزئیات دارایی کیف پول‌ها',
    builder: (_) => CurrenciesBreakdown(list: currencyBreakdownList, mainCurrencyName: mainCurrencyName),
  );
}

class CurrenciesBreakdown extends StatelessWidget {
  const CurrenciesBreakdown({super.key, required this.list, required this.mainCurrencyName});

  final List<CurrencyBreakdownItem> list;
  final String? mainCurrencyName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(space(6), space(6), space(6), space(10)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) SizedBox(height: space(3)),
            Container(
              padding: EdgeInsets.symmetric(vertical: space(3)),
              decoration: BoxDecoration(
                border: i == list.length - 1 ? null : Border(bottom: BorderSide(color: p.border10)),
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: space(1),
                children: [
                  Text(
                    '${formatNumberWithCommas(jsRound(list[i].amount))} ${list[i].currency}',
                    style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10),
                  ),
                  if (!list[i].isMain)
                    Text(
                      '( معادل ${formatNumberWithCommas(jsRound(list[i].amountInMain))} ${mainCurrencyName ?? ''})',
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.primary, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
