// Port of components/view-component/dashboard/widgets/my-installments.vue:
// the next [size] installments: unpaid ones (also overdue), and paid ones
// still to come (marked پرداخت شد), in date order; each with its loan's
// icon, title, date (red once past), amount (toman and rial in the main one
// of the two) and a pie of how far into the loan it is.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../stores/loan/loan_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/number_to_persian_ordinal.dart';
import '../../../common/base/base_icon.dart';
import '../../../general/progress.dart';
import 'widget_card.dart';

List<int> _parse(String date) => date.split('/').map((s) => int.tryParse(s) ?? 0).toList();

/// The installments the widget lists (remainingPayments).
List<Rec> upcomingInstallments(List<LoanMonth> months, {int size = 3, DateTime? now}) {
  final today = _parse(getCurrentJalaaliDateTime(now: now));
  bool isAfterToday(String date) {
    final d = _parse(date);
    return d[0] > today[0] ||
        (d[0] == today[0] && d[1] > today[1]) ||
        (d[0] == today[0] && d[1] == today[1] && d[2] >= today[2]);
  }

  bool isPaid(Rec installment) =>
      (installment['paidPayments'] as List? ?? const []).contains(installment['currentPayment']);

  final result = <Rec>[];
  for (final month in months) {
    for (final payment in month.payments) {
      if (!isPaid(payment)) {
        result.add(payment);
      } else if (isAfterToday('${payment['date']}')) {
        result.add(payment);
      }
      if (result.length >= size) break;
    }
    if (result.length >= size) break;
  }
  return result;
}

class MyInstallmentsWidget extends ConsumerWidget {
  const MyInstallmentsWidget({super.key, this.size = 3, this.onOpenActions});

  final int size;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final payments = upcomingInstallments(ref.watch(loanProvider).loanPaymentsByMonth, size: size);
    final today = _parse(getCurrentJalaaliDateTime());
    bool isAfterToday(String date) {
      final d = _parse(date);
      return d[0] > today[0] ||
          (d[0] == today[0] && d[1] > today[1]) ||
          (d[0] == today[0] && d[1] == today[1] && d[2] >= today[2]);
    }

    return WidgetCard(
      widgetKey: 'my-installments',
      title: 'اقساط من',
      routeLabel: 'مشاهده بیشتر و پرداخت..',
      routeName: 'loan',
      onOpenActions: onOpenActions,
      child: payments.isEmpty
          ? const WidgetNoContent(icon: 'loan', text: 'هیچ قسط باقیمانده‌ای ندارید!')
          : Column(
              children: [
                for (var i = 0; i < payments.length; i++)
                  () {
                    final payment = payments[i];
                    final isPaid =
                        (payment['paidPayments'] as List? ?? const []).contains(payment['currentPayment']);
                    final overdue = !isAfterToday('${payment['date']}');
                    final shown = main.toMainUnit(payment['amount'], payment['currency']);
                    final current = jsNumber(payment['currentPayment']);
                    final total = jsNumber(payment['totalPaymentsCount']);
                    return Container(
                      key: ValueKey('dashboard-installment-${payment['loanId']}-${payment['currentPayment']}'),
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                      decoration: BoxDecoration(
                        border: i == payments.length - 1 ? null : Border(bottom: BorderSide(color: p.border10)),
                      ),
                      child: Row(
                        children: [
                          if (isPaid)
                            SizedBox(
                              width: 30,
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: Container(
                                  padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
                                  decoration:
                                      BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(space(4))),
                                  child: const Text('پرداخت شد',
                                      softWrap: false,
                                      style: TextStyle(fontFamily: kFontFamily, fontSize: 8, color: Color(0xFFFAFAFA))),
                                ),
                              ),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 24,
                                      height: 24,
                                      alignment: Alignment.center,
                                      decoration:
                                          BoxDecoration(shape: BoxShape.circle, color: p.iconOrPrimary(payment['color'])),
                                      child: BaseIcon(
                                          jsTruthy(payment['icon']) ? '${payment['icon']}' : 'miscellaneous',
                                          size: 14,
                                          color: p.textOnMinor10),
                                    ),
                                    SizedBox(width: space(1)),
                                    Expanded(
                                      child: Text('${payment['title'] ?? ''}',
                                          maxLines: 1,
                                          softWrap: false,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain10)),
                                    ),
                                  ],
                                ),
                                SizedBox(height: space(1)),
                                Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: '${payment['date']}'),
                                    if (overdue) const TextSpan(text: ' (سررسید گذشته) ', style: TextStyle(fontSize: 10)),
                                  ]),
                                  style: TextStyle(
                                      fontFamily: kFontFamily, fontSize: 12, color: overdue ? p.error : p.textOnMain30),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: space(2)),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // a toman loan's installment in rial when rial is
                              // the main currency, and back
                              Text('${formatNumberWithCommas(shown.amount)} ${shown.currency ?? ''}',
                                  style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain20)),
                              SizedBox(height: space(1)),
                              Container(
                                padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
                                decoration: BoxDecoration(
                                    color: const Color(0x2053C5D5), borderRadius: BorderRadius.circular(space(4))),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ProgressPie(
                                      percentage: total > 0 ? (current / total * 100).toDouble() : 0,
                                      size: 20,
                                    ),
                                    SizedBox(width: space(1)),
                                    Text('قسط ${numberToPersianOrdinal(payment['currentPayment'] ?? 0)}',
                                        style: TextStyle(fontFamily: kFontFamily, fontSize: 10, color: p.textOnMain30)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }(),
              ],
            ),
    );
  }
}
