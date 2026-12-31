// Port of components/view-component/dashboard/credit-resource.component.vue:
// a credit wallet among the dashboard's wallets, with only what's left of
// each credit it has.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';
import '../../../constants/credit_wallets.dart';
import '../../../stores/transaction/transaction_notifier.dart' show creditStatementsProvider;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../tools/credit/credit_provider_logo.dart';

class CreditResourceCard extends ConsumerWidget {
  const CreditResourceCard({super.key, required this.wallet});

  final Map<String, dynamic> wallet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final kinds = ref.watch(creditStatementsProvider)[wallet['id']]?.kinds ?? const {};
    final credits = [
      for (final MapEntry(key: kind, value: credit) in kinds.entries)
        if (credit != null) (kind: kind, left: main.toMainUnit(math.max<num>(0, credit.remaining), wallet['currency'])),
    ];

    // the same card, and height, as ResourceCard's
    return Container(
      constraints: const BoxConstraints(minWidth: 120, minHeight: 84),
      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(5)),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.r3x),
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CreditProviderLogo.of(wallet, size: 28),
              SizedBox(width: space(2)),
              // the amounts widen the card, a long name doesn't
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(
                  '${wallet['name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10),
                ),
              ),
            ],
          ),
          SizedBox(height: space(1)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, credit) in credits.indexed) ...[
                if (i > 0) SizedBox(width: space(4)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Opacity(
                      opacity: 0.65,
                      child: Text(
                        '${creditKindLabels[credit.kind]} (${credit.left.currency ?? ''})',
                        style: TextStyle(
                            fontFamily: kFontFamily, fontSize: 10, height: 12 / 10, color: p.textOnMain20),
                      ),
                    ),
                    Text(
                      formatNumberWithCommas(credit.left.amount),
                      key: ValueKey('credit-left-${credit.kind}'),
                      style: TextStyle(
                          fontFamily: kFontFamily,
                          fontSize: 14,
                          height: 16 / 14,
                          fontWeight: FontWeight.w500,
                          color: p.textOnMain10),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
