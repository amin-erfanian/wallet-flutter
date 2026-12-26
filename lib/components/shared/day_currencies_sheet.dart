// Port of components/shared/day-currencies-sheet.vue: a day's income,
// expense and net per currency, like the wallets' currency breakdown.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/js_values.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';

typedef CurrencyBalance = ({String currency, num income, num expense, num balance});

Future<void> showDayCurrenciesSheet(BuildContext context, List<CurrencyBalance> balances) {
  final p = context.palette;
  return showPoolatoSheet<void>(
    context,
    mutedHandle: true,
    backgroundColor: p.surfaceContainer,
    builder: (_) => DayCurrenciesSheet(balances: balances),
  );
}

class DayCurrenciesSheet extends StatelessWidget {
  const DayCurrenciesSheet({super.key, required this.balances});

  /// { currency, income, expense, balance } per currency
  final List<CurrencyBalance> balances;

  static String _format(num value) => formatNumberWithCommas(jsNum(jsRound(value * 100) / 100));
  static String _signOf(num value) => value > 0 ? '+' : value < 0 ? '-' : '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('جمع تراکنش‌ها به تفکیک ارز', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(4)),
          Container(
            padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: p['surface-container-lowest'],
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < balances.length; i++)
                  Container(
                    key: ValueKey('day-currency-${balances[i].currency}'),
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: EdgeInsets.symmetric(vertical: space(2)),
                    decoration: BoxDecoration(
                      border: i == balances.length - 1
                          ? null
                          : Border(bottom: BorderSide(color: p['surface-outline-variant'])),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            balances[i].currency,
                            style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
                          ),
                        ),
                        SizedBox(width: space(3)),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${_signOf(balances[i].balance)}${_format(balances[i].balance.abs())}',
                              textDirection: TextDirection.ltr,
                              softWrap: false,
                              style: PoolatoTypography.vTitleSmall.copyWith(
                                color: balances[i].balance > 0
                                    ? p.success
                                    : balances[i].balance < 0
                                        ? p.error
                                        : p.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'درآمد ${_format(balances[i].income)} · خرج ${_format(balances[i].expense)}',
                              softWrap: false,
                              style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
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
