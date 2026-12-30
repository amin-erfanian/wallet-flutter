// Port of components/view-component/tools/credit/credit-wallets-list.vue: the
// credit wallets on the wallets page, under what's left of them all; or a
// button for the first one.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/credit_wallets.dart';
import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../stores/resource/resource_notifier.dart' show creditWalletsProvider;
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/credit_bill_utilities.dart';
import '../../../../utilities/credit_wallet_utilities.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import 'credit_meters.dart';
import 'credit_provider_logo.dart';

const String _totalsCurrency = 'تومان';

/// A statement's credits as the meters take them.
Map<String, CreditLeft?> creditsLeftOf(CreditStatement statement) => {
      for (final MapEntry(:key, :value) in statement.kinds.entries)
        key: value == null ? null : (limit: value.limit, remaining: value.remaining),
    };

/// Each kind summed on its own, in toman; null when no wallet has it.
Map<String, CreditLeft?> getCreditTotals(
    List<Map<String, dynamic>> wallets, Map<Object?, CreditStatement> statements, MainCurrency main) {
  CreditLeft? sumOf(String kind) {
    CreditLeft? total;
    for (final wallet in wallets) {
      final credit = statements[wallet['id']]?.kinds[kind];
      if (credit == null) continue;
      num inTotals(num amount) => main.convertToCurrency(amount, wallet['currency'], _totalsCurrency);
      total = (
        limit: (total?.limit ?? 0) + inTotals(credit.limit),
        // one wallet over its limit takes nothing from the others
        remaining: (total?.remaining ?? 0) + inTotals(math.max(0, credit.remaining)),
      );
    }
    return total;
  }

  return {for (final kind in creditKinds) kind: sumOf(kind)};
}

class CreditWalletsList extends ConsumerWidget {
  const CreditWalletsList({super.key, required this.onOpenWallet, required this.onAddWallet});

  final ValueChanged<Map<String, dynamic>> onOpenWallet;
  final VoidCallback onAddWallet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final wallets = ref.watch(creditWalletsProvider);
    final statements = ref.watch(creditStatementsProvider);
    final title = PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface);

    if (wallets.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: space(10), horizontal: space(6)),
        child: Column(
          children: [
            Text('هنوز کیف اعتباری نداری', textAlign: TextAlign.center, style: title),
            SizedBox(height: space(2)),
            Text('اعتبار اسنپ‌پی، دیجی‌پی و سرویس‌های دیگر را اینجا دنبال کن.',
                textAlign: TextAlign.center, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
            SizedBox(height: space(4)),
            BaseButton(
              key: const ValueKey('credit-wallets-add'),
              prependIcon: 'add',
              onPressed: onAddWallet,
              child: const Text('افزودن کیف اعتباری'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('مجموع اعتبارات فعال', style: title),
              SizedBox(height: space(3)),
              CreditMeters(
                credits: getCreditTotals(wallets, statements, ref.watch(mainCurrencyProvider)),
                currency: _totalsCurrency,
                fullLabels: true,
              ),
            ],
          ),
        ),
        SizedBox(height: space(3)),
        Text('اعتبارات فعال', style: title),
        for (final wallet in wallets) ...[
          SizedBox(height: space(3)),
          _card(p, wallet, statements[wallet['id']]!),
        ],
      ],
    );
  }

  Widget _card(PoolatoColors p, Map<String, dynamic> wallet, CreditStatement statement) => Semantics(
        button: true,
        child: GestureDetector(
          key: ValueKey('credit-wallet-${wallet['id']}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onOpenWallet(wallet),
          child: Container(
            padding: EdgeInsets.all(space(3.5)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CreditProviderLogo.of(wallet),
                    SizedBox(width: space(3)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${wallet['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                          Text(getCreditKindsText(wallet['credit'] as Map),
                              style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    SizedBox(width: space(3)),
                    BaseIcon('chevron-left', size: 16, color: p.onSurfaceVariant),
                  ],
                ),
                SizedBox(height: space(3)),
                CreditMeters(credits: creditsLeftOf(statement), currency: wallet['currency']),
              ],
            ),
          ),
        ),
      );
}
