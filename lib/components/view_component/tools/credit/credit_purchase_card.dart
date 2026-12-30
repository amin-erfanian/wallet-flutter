// Port of components/view-component/tools/credit/credit-purchase-card.vue: a
// purchase in installments, and how far it's paid back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/credit_wallets.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/credit_bill_utilities.dart';
import 'credit_bill_card.dart' show creditMonthName;
import 'credit_meters.dart';

class CreditPurchaseCard extends ConsumerWidget {
  const CreditPurchaseCard({super.key, required this.purchase, required this.currency, required this.onOpen});

  final CreditPurchase purchase;
  final Object? currency;

  /// Not called for one from before the wallet: it has no transaction.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    String format(num amount) => formatCreditAmount(main, amount, currency);
    final title = PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface);
    final hint = PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant);
    final next = purchase.next;

    return Semantics(
      button: !purchase.isOpening,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: purchase.isOpening ? null : onOpen,
        child: Container(
          padding: EdgeInsets.all(space(3.5)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(purchase.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: title)),
                  SizedBox(width: space(2)),
                  Text(format(purchase.total), style: title),
                ],
              ),
              SizedBox(height: space(2)),
              Row(
                children: [
                  Text('${purchase.paidCount} از ${purchase.count} پرداخت شده', style: hint),
                  SizedBox(width: space(2)),
                  Expanded(
                    child: Text(
                      next == null
                          ? 'تسویه شد'
                          : 'قسط بعدی ${format(next.amount - next.paid)} · ${creditMonthName(next.dueDate)}',
                      textAlign: TextAlign.end,
                      style: hint,
                    ),
                  ),
                ],
              ),
              SizedBox(height: space(2)),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: purchase.paidCount / purchase.count,
                  minHeight: 6,
                  backgroundColor: p['surface-outline-variant'],
                  color: creditKindColor(p, creditInstallment),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
