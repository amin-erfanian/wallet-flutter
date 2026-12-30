// Port of components/view-component/tools/credit/credit-meters.vue and
// credit-meter.vue: a wallet's credits side by side (a single one takes the
// whole width), each what's left of its limit, as a number and a filled bar.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/credit_wallets.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/credit_wallet_utilities.dart';
import '../../../../utilities/data_convertor_utilities.dart';

/// A credit's color: the primary one, or blue for installments.
Color creditKindColor(PoolatoColors p, String kind) => kind == creditMonthly ? p.primary : p.icon(creditWalletColor);

/// An amount of a credit wallet, in the main one of toman and rial.
String formatCreditAmount(MainCurrency main, num amount, Object? currency) =>
    formatNumberWithCommas(main.toMainUnit(amount, currency).amount);

/// A credit's name with its colored dot.
class CreditKindDot extends StatelessWidget {
  const CreditKindDot(this.kind, {super.key});

  final String kind;

  @override
  Widget build(BuildContext context) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(shape: BoxShape.circle, color: creditKindColor(context.palette, kind)),
      );
}

typedef CreditLeft = ({num limit, num remaining});

class CreditMeters extends ConsumerWidget {
  const CreditMeters({
    super.key,
    required this.credits,
    required this.currency,
    this.fullLabels = false,
    this.raised = false,
  });

  /// By kind; null for one the wallet lacks.
  final Map<String, CreditLeft?> credits;
  final Object? currency;

  /// "اعتبار ماهانه" instead of "ماهانه"
  final bool fullLabels;

  /// on the page itself, not inside a card
  final bool raised;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final kinds = getCreditKinds(credits);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final kind in kinds) ...[
            if (kind != kinds.first) SizedBox(width: space(2)),
            Expanded(child: _meter(p, main, kind, credits[kind]!)),
          ],
        ],
      ),
    );
  }

  Widget _meter(PoolatoColors p, MainCurrency main, String kind, CreditLeft credit) {
    final (:limit, :remaining) = credit;
    final percent = getRemainingPercent(remaining: remaining, limit: limit);
    return Container(
      key: ValueKey('credit-meter-$kind'),
      padding: EdgeInsets.all(space(raised ? 3.5 : 3)),
      decoration: BoxDecoration(
        color: raised ? p.surfaceContainer : p.surfaceContainerLow,
        borderRadius: BorderRadius.circular(raised ? space(4) : Radii.r3x),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${fullLabels ? 'اعتبار ' : ''}${creditKindLabels[kind]}',
                    style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                Text(formatCreditAmount(main, math.max(0, remaining), currency),
                    style: PoolatoTypography.vTitleSmall
                        .copyWith(fontSize: 16, color: remaining <= 0 ? p.error : p.onSurface)),
                Text('از ${formatCreditAmount(main, limit, currency)}',
                    style: TextStyle(
                        fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
              ],
            ),
          ),
          SizedBox(width: space(2)),
          Semantics(
            image: true,
            label: '$percent٪ باقی‌مانده',
            child: Container(
              width: 8,
              height: 60,
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.antiAlias,
              decoration:
                  BoxDecoration(color: p['surface-outline-variant'], borderRadius: BorderRadius.circular(999)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.ease,
                width: 8,
                height: 60 * percent / 100,
                decoration:
                    BoxDecoration(color: creditKindColor(p, kind), borderRadius: BorderRadius.circular(999)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
