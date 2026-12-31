// Port of components/view-component/tools/credit/credit-bill-card.vue: the
// next bill, everything due to the service in one month, paid together.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/credit_wallets.dart';
import '../../../../constants/jalaali_data.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/credit_bill_utilities.dart';
import '../../../../utilities/credit_wallet_utilities.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../common/base/base_button.dart';
import 'credit_meters.dart';

const int _urgentDays = 7;

/// The month's name of a 'jy/jm' or a date.
String creditMonthName(String month) => JALAALI_MONTH_NAMES[int.parse(month.split('/')[1]) - 1];

class CreditBillCard extends ConsumerWidget {
  const CreditBillCard({super.key, required this.bill, required this.wallet, required this.onPay});

  final CreditBill bill;
  final Map<String, dynamic> wallet;
  final VoidCallback onPay;

  String _lineText(CreditBillLine line) {
    // the bill's own date is on top
    final dayText = line.dueDate == bill.dueDate ? '' : ' · ${formatDueDay(line.dueDate)}';
    if (line.kind == creditMonthly) {
      return 'خریدهای ماهانه ${creditMonthName(line.month)} (${line.count})$dayText';
    }
    if (line.number == 0) return '${line.title} · پیش‌پرداخت';
    return '${line.title} · قسط ${line.number} از ${line.count}$dayText';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    String format(num amount) => formatCreditAmount(main, amount, wallet['currency']);

    final daysLeft = getBillDaysLeft(bill, getCurrentJalaaliDateTime());
    final isUrgent = daysLeft <= _urgentDays;
    final daysText = daysLeft == 0 ? 'امروز' : (daysLeft > 0 ? '$daysLeft روز مانده' : '${-daysLeft} روز گذشته');
    final small = PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant);
    final amountStyle = small.copyWith(fontWeight: FontWeight.w700, color: p.onSurface);

    Widget line(String text, Widget amount, {String? kind}) => Padding(
          padding: EdgeInsets.only(top: space(1.5)),
          child: Row(
            children: [
              if (kind != null) ...[CreditKindDot(kind), SizedBox(width: space(1.5))],
              Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
              SizedBox(width: space(2)),
              amount,
            ],
          ),
        );

    return Container(
      key: const ValueKey('credit-bill'),
      padding: EdgeInsets.all(space(3.5)),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(space(4)),
        border: Border.all(color: isUrgent ? p.error.withValues(alpha: 0.4) : Colors.transparent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('پرداخت ${creditMonthName(bill.month)}',
                        style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                    Text('سررسید: ${formatDueDay(bill.dueDate)}', style: small),
                  ],
                ),
              ),
              SizedBox(width: space(2.5)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(format(bill.remaining),
                      key: const ValueKey('credit-bill-remaining'),
                      style: PoolatoTypography.vTitleSmall.copyWith(fontSize: 16, color: p.onSurface)),
                  SizedBox(height: space(0.5)),
                  Container(
                    padding: EdgeInsets.symmetric(vertical: space(0.5), horizontal: space(2)),
                    decoration: BoxDecoration(
                      color: isUrgent ? p.checkBadge('bounced-bg') : p.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(daysText,
                        style: TextStyle(
                          fontFamily: kFontFamily,
                          fontSize: 11,
                          height: 16 / 11,
                          color: isUrgent ? p.checkBadge('bounced-fg') : p.onSurfaceVariant,
                        )),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: space(3)),
          Container(
            padding: EdgeInsets.only(top: space(1)),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.surfaceContainerHigh))),
            child: Column(
              children: [
                for (final item in getBillLines(bill))
                  line(_lineText(item), Text(format(item.amount), style: amountStyle), kind: item.kind),
                if (bill.paid > 0)
                  line(
                    'پرداخت‌شده',
                    Text('-${format(bill.paid)}',
                        textDirection: TextDirection.ltr, style: amountStyle.copyWith(color: p.success)),
                  ),
              ],
            ),
          ),
          SizedBox(height: space(3)),
          BaseButton(key: const ValueKey('credit-bill-pay'), isBlock: true, onPressed: onPay, child: const Text('پرداخت')),
        ],
      ),
    );
  }
}
