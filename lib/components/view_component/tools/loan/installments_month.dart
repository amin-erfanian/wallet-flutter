// Port of components/view-component/tools/loan/installments-month.vue: the
// installments tab, one month at a time (arrows, or a sideways swipe: to the
// right shows the next month). A card with the month's total, paid and
// remaining (per currency, toman and rial as the main one of the two; an
// arrow turns red when an overdue installment lies that way), then the
// month's installments in sections: overdue, not due yet, paid. A section
// in several currencies sums in the main currency; its ⓘ shows the totals
// currency by currency. A row opens its installment. A credit wallet's bill of
// a month is one row too; it opens the wallet's page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/currencies.dart';
import '../../../../constants/jalaali_data.dart';
import '../../../../stores/loan/loan_notifier.dart';
import '../../../../stores/resource/resource_notifier.dart' show creditWalletsProvider;
import '../../../../stores/transaction/transaction_notifier.dart' show creditStatementsProvider;
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/credit_wallet_utilities.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/loan_overview_utilities.dart' show daysFromToday;
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../common/base/base_modal.dart';
import '../../../../views/tools/resources/credit_wallet_detail.dart' show openCreditWalletDetail;
import '../credit/credit_provider_logo.dart';

List<int> _parseDate(String date) => date.split('/').map((p) => int.tryParse(p) ?? 0).toList();

// months counted from year 0, so two months compare as numbers
int _toMonthIndex(int year, int month) => year * 12 + month - 1;

typedef _Sum = ({List<({String currency, num total})> totals, bool isConverted, String text});

class InstallmentsMonth extends ConsumerStatefulWidget {
  const InstallmentsMonth({super.key, required this.onOpenInstallment});

  /// the installment row's item (loanId, currentPayment, ...)
  final ValueChanged<Rec> onOpenInstallment;

  @override
  ConsumerState<InstallmentsMonth> createState() => _InstallmentsMonthState();
}

class _InstallmentsMonthState extends ConsumerState<InstallmentsMonth> {
  // the month on screen, as a year and a month (1-12); starts at this month
  late ({int year, int month}) _shownMonth = () {
    final today = _parseDate(getCurrentJalaaliDateTime());
    return (year: today[0], month: today[1]);
  }();

  int get _shownIndex => _toMonthIndex(_shownMonth.year, _shownMonth.month);

  void _moveMonth(int step) {
    final index = _shownIndex + step;
    setState(() => _shownMonth = (year: (index / 12).floor(), month: (index % 12) + 1));
  }

  // as in the period filter: a swipe to the right shows the next month
  static const double _swipeThreshold = 50;
  Offset? _swipeStart;

  String get _monthTitle {
    final m = _shownMonth.month;
    return '${m >= 1 && m <= 12 ? JALAALI_MONTH_NAMES[m - 1] : ''} ${_shownMonth.year}';
  }

  // The loans' installments and the credit wallets' bills by month. A bill is
  // one row, however many purchases are in it, shaped like an installment
  List<LoanMonth> _paymentsByMonth() {
    final months = {for (final m in ref.watch(loanProvider).loanPaymentsByMonth) m.key: [...m.payments]};
    final statements = ref.watch(creditStatementsProvider);
    for (final wallet in ref.watch(creditWalletsProvider)) {
      for (final bill in statements[wallet['id']]!.bills) {
        months.putIfAbsent(bill.month, () => []).add({
          'loanId': 'credit-${wallet['id']}',
          'creditWallet': wallet,
          'title': wallet['name'],
          'currency': wallet['currency'],
          'amount': bill.remaining != 0 ? bill.remaining : bill.amount,
          'date': bill.dueDate,
          'rangeText': formatSettlementRange(bill.dueDate, settlementOf(wallet['credit'])),
          'currentPayment': 1,
          'totalPaymentsCount': 1,
          'paidPayments': [if (bill.remaining == 0) 1],
        });
      }
    }
    return [for (final e in months.entries) (key: e.key, payments: e.value)];
  }

  bool _isPaid(Rec item) => (item['paidPayments'] as List? ?? const []).contains(item['currentPayment']);

  // the same order in both tiles, so a currency sits on the same line in
  // each: the main currency first, then the app's currency list
  int _currencyRank(MainCurrency main, String name) {
    if (name == main.mainCurrency?['name']) return -1;
    final index = currencies.indexWhere((c) => c['name'] == name);
    return index == -1 ? currencies.length : index;
  }

  // loans may use different currencies: one total for each, toman and rial
  // counting as the main one of the two
  List<({String currency, num total})> _totalsByCurrency(MainCurrency main, List<Rec> list) {
    final totals = <String, num>{};
    for (final item in list) {
      final n = jsNumber(removeCommas(item['amount']));
      final shown = main.toMainUnit(n.isNaN ? 0 : n, item['currency']);
      final shownNumber = jsNumber(shown.amount);
      final currency = '${shown.currency}';
      totals[currency] = (totals[currency] ?? 0) + (shownNumber.isNaN ? 0 : shownNumber);
    }
    final rows = [for (final e in totals.entries) (currency: e.key, total: e.value)];
    final indexed = [for (var i = 0; i < rows.length; i++) (i, rows[i])]
      ..sort((a, b) {
        final d = _currencyRank(main, a.$2.currency) - _currencyRank(main, b.$2.currency);
        return d != 0 ? d : a.$1 - b.$1;
      });
    return [for (final e in indexed) e.$2];
  }

  String _formatAmount(num amount) => formatNumberWithCommas(jsNum(jsRound(amount * 100) / 100));

  // one currency is summed as it is; several are summed in the main
  // currency, and their own totals are kept for the details
  _Sum _sumOf(MainCurrency main, List<Rec> list) {
    final totals = _totalsByCurrency(main, list);
    if (totals.length <= 1) {
      final only = totals.isEmpty ? null : totals.first;
      return (totals: totals, isConverted: false, text: only == null ? '' : '${_formatAmount(only.total)} ${only.currency}');
    }
    final total = totals.fold<num>(0, (sum, row) => sum + main.convertToMainCurrency(row.total, row.currency));
    return (totals: totals, isConverted: true, text: '${_formatAmount(total)} ${main.mainCurrency?['name'] ?? ''}');
  }

  String _rowTitle(Rec item) {
    final name = (item['counterparty'] as Map?)?['name'];
    return jsTruthy(name) ? '$name · ${item['title']}' : '${item['title']}';
  }

  String _dayAndMonth(String date) {
    final p = _parseDate(date);
    return '${p[2]} ${p[1] >= 1 && p[1] <= 12 ? JALAALI_MONTH_NAMES[p[1] - 1] : ''}';
  }

  String _statusText(Rec item) => switch (item['status']) {
        'paid' => '✓ پرداخت شد',
        'overdue' => '${-(item['days'] as int)} روز دیرکرد',
        'today' => 'امروز',
        _ => '${item['days']} روز دیگر',
      };

  Future<void> _openSum(PoolatoColors p, MainCurrency main, String title, _Sum sum) => showBaseModal<void>(
        context,
        builder: (modalContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: space(1)),
              child: Text('مجموع $title · $_monthTitle', style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
            ),
            for (final row in sum.totals) ...[
              SizedBox(height: space(2.5)),
              Row(
                children: [
                  Expanded(
                      child: Text(row.currency, style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant))),
                  Text(_formatAmount(row.total),
                      style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                ],
              ),
            ],
            SizedBox(height: space(2.5)),
            Container(
              padding: EdgeInsets.only(top: space(2.5)),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p['surface-outline-variant']))),
              child: Row(
                children: [
                  Expanded(
                    child: Text('مجموع به ${main.mainCurrency?['name'] ?? ''}',
                        style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                  ),
                  Text(sum.text, style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                ],
              ),
            ),
            SizedBox(height: space(2.5)),
            Text('با نرخ فعلی ارزها محاسبه شده است.',
                style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariantLow)),
            SizedBox(height: space(1) + space(2.5)),
            BaseButton(
              isBlock: true,
              variant: ButtonVariant.tonal,
              onPressed: () => Navigator.of(modalContext).pop(),
              child: const Text('بستن'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final months = _paymentsByMonth();

    // the months with an unpaid installment past its date, so the arrow
    // toward them stands out
    final overdueMonthIndexes = [
      for (final m in months)
        if (m.payments.any((pay) => !_isPaid(pay) && daysFromToday('${pay['date']}') < 0))
          () {
            final k = _parseDate(m.key);
            return _toMonthIndex(k[0], k[1]);
          }(),
    ];
    final hasOverdueBefore = overdueMonthIndexes.any((i) => i < _shownIndex);
    final hasOverdueAfter = overdueMonthIndexes.any((i) => i > _shownIndex);

    final key = '${_shownMonth.year}/${_shownMonth.month}';
    final monthPayments = [for (final m in months) if (m.key == key) ...m.payments];
    final payments = [
      for (final payment in monthPayments)
        () {
          final days = daysFromToday('${payment['date']}');
          var status = 'upcoming';
          if (_isPaid(payment)) {
            status = 'paid';
          } else if (days < 0) {
            status = 'overdue';
          } else if (days == 0) {
            status = 'today';
          }
          return <String, dynamic>{...payment, 'days': days, 'status': status};
        }(),
    ];
    final paidPayments = [for (final pay in payments) if (pay['status'] == 'paid') pay];
    final unpaidPayments = [for (final pay in payments) if (pay['status'] != 'paid') pay];

    final tiles = [
      (key: 'total', title: 'مجموع اقساط', count: payments.length, totals: _totalsByCurrency(main, payments)),
      (key: 'paid', title: 'پرداخت‌شده', count: paidPayments.length, totals: _totalsByCurrency(main, paidPayments)),
      (key: 'remaining', title: 'باقی‌مانده', count: unpaidPayments.length, totals: _totalsByCurrency(main, unpaidPayments)),
    ];

    final sections = [
      (key: 'overdue', title: 'دیرکرد', items: [for (final pay in payments) if (pay['status'] == 'overdue') pay]),
      (
        key: 'upcoming',
        title: 'سررسید نشده',
        items: [for (final pay in payments) if (pay['status'] == 'today' || pay['status'] == 'upcoming') pay],
      ),
      (key: 'paid', title: 'پرداخت‌شده', items: paidPayments),
    ];

    Widget navButton(int step, bool overdue) => Semantics(
          button: true,
          label: step < 0 ? 'ماه قبل' : 'ماه بعد',
          child: GestureDetector(
            key: ValueKey('installments-month-${step < 0 ? 'prev' : 'next'}'),
            onTap: () => _moveMonth(step),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.surfaceContainer,
                border: Border.all(color: overdue ? p.error : p['surface-outline-variant']),
              ),
              child: Transform.flip(
                flipX: step < 0,
                child: BaseIcon('chevron-left', size: 18, color: overdue ? p.error : p.onSurface),
              ),
            ),
          ),
        );

    Widget tile(({String key, String title, int count, List<({String currency, num total})> totals}) tile) {
      final dotColor = switch (tile.key) {
        'paid' => p.success,
        'total' => p.onSurfaceVariantLow,
        _ => p.error,
      };
      return Container(
        key: ValueKey('installments-tile-${tile.key}'),
        padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
        decoration: BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(space(3))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: space(1.5),
              children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor)),
                Text(tile.title, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                if (tile.count > 0)
                  Text('· ${tile.count} قسط',
                      style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariantLow)),
              ],
            ),
            SizedBox(height: space(0.5)),
            if (tile.totals.isNotEmpty)
              for (final row in tile.totals)
                // a long amount wraps its currency below it
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: space(2),
                  children: [
                    Text(formatNumberWithCommas(jsNum(row.total)),
                        style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                    Text(row.currency,
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                  ],
                )
            else
              Text('0', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          ],
        ),
      );
    }

    return Padding(
      // room to scroll the last rows above the bottom navigation
      padding: EdgeInsets.only(bottom: space(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // swiped sideways, like the transactions' period filter, to change the month
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (d) => _swipeStart = d.globalPosition,
            onHorizontalDragCancel: () => _swipeStart = null,
            onHorizontalDragEnd: (d) {
              final start = _swipeStart;
              _swipeStart = null;
              if (start == null) return;
              final velocity = d.velocity.pixelsPerSecond.dx;
              final deltaX = d.globalPosition.dx - start.dx;
              if (deltaX.abs() >= _swipeThreshold) {
                _moveMonth(deltaX > 0 ? 1 : -1);
              } else if (velocity.abs() > 800) {
                _moveMonth(velocity > 0 ? 1 : -1);
              }
            },
            child: Container(
              padding: EdgeInsets.all(space(4)),
              decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      navButton(-1, hasOverdueBefore),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BaseIcon('calendar.outline', size: 20, color: p.onSurface),
                          SizedBox(width: space(2)),
                          Text('اقساط $_monthTitle',
                              key: const ValueKey('installments-month-title'),
                              style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                        ],
                      ),
                      navButton(1, hasOverdueAfter),
                    ],
                  ),
                  SizedBox(height: space(3.5)),
                  // the month's total across the top, then paid and remaining
                  // side by side, always the same width
                  tile(tiles[0]),
                  SizedBox(height: space(2)),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tile(tiles[1])),
                        SizedBox(width: space(2)),
                        Expanded(child: tile(tiles[2])),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (payments.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: space(3) + space(6), bottom: space(6)),
              child: Text('قسطی در $_monthTitle ندارید.',
                  textAlign: TextAlign.center, style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
            ),
          for (final section in sections)
            if (section.items.isNotEmpty) ...[
              SizedBox(height: space(3) + space(2)),
              _sectionHeader(p, main, section.key, section.title, section.items.length, _sumOf(main, section.items)),
              SizedBox(height: space(3)),
              for (var i = 0; i < section.items.length; i++) ...[
                if (i > 0) SizedBox(height: space(2)),
                _row(p, main, section.items[i]),
              ],
            ],
        ],
      ),
    );
  }

  Widget _sectionHeader(PoolatoColors p, MainCurrency main, String key, String title, int count, _Sum sum) {
    final isOverdue = key == 'overdue';
    final titleColor = isOverdue ? p.error : (key == 'paid' ? p.onSurfaceVariant : p.onSurface);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: space(1)),
      child: Row(
        children: [
          Text(title, style: PoolatoTypography.vTitleSmall.copyWith(color: titleColor)),
          SizedBox(width: space(2)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              color: isOverdue ? p['error-container'] : p['surface-outline-variant'],
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('$count',
                style: TextStyle(
                    fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: isOverdue ? p.error : p.onSurfaceVariant)),
          ),
          const Spacer(),
          // the section's amount, at the far end of its title
          Text(sum.text, style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurfaceVariant)),
          if (sum.isConverted) ...[
            SizedBox(width: space(1)),
            Semantics(
              button: true,
              label: 'جزئیات مبلغ به تفکیک ارز',
              child: GestureDetector(
                key: ValueKey('installments-sum-$key'),
                onTap: () => _openSum(p, main, title, sum),
                child: BaseIcon('info-circle.outline', size: 16, color: p.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(PoolatoColors p, MainCurrency main, Rec item) {
    final status = '${item['status']}';
    final isPaid = status == 'paid';
    final loanColor = p.iconOrPrimary(item['color']);
    final creditWallet = item['creditWallet'] as Rec?;
    final borderColor = switch (status) {
      'overdue' => p.error,
      'today' => p['on-info-container'],
      _ => Colors.transparent,
    };
    final pill = switch (status) {
      'overdue' => (bg: p['error-container'], fg: p.error),
      'today' => (bg: p['info-container'], fg: p['on-info-container']),
      'paid' => (bg: p['success-container'], fg: p['on-success-container']),
      _ => (bg: p.surfaceContainerHigh, fg: p.onSurfaceVariant),
    };
    final shown = main.toMainUnit(item['amount'], item['currency']);
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey('installment-row-${item['loanId']}-${item['currentPayment']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => creditWallet != null
            ? openCreditWalletDetail(context, creditWallet['id'])
            : widget.onOpenInstallment(item),
        child: Container(
          padding: EdgeInsets.all(space(3)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(3)),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              if (creditWallet != null)
                CreditProviderLogo.of(creditWallet)
              else
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPaid ? p.surfaceContainerHigh : loanColor.withValues(alpha: 0.12),
                  ),
                  child: BaseIcon(jsTruthy(item['icon']) ? '${item['icon']}' : 'miscellaneous',
                      size: 20, color: isPaid ? p.onSurfaceVariant : loanColor),
                ),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // a bank and a long title can take two lines
                    Text(_rowTitle(item),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.vTitleSmall.copyWith(color: isPaid ? p.onSurfaceVariant : p.onSurface)),
                    SizedBox(height: space(0.5)),
                    Text(
                        creditWallet != null
                            ? 'مهلت ${item['rangeText']}'
                            : 'قسط ${item['currentPayment']} از ${item['totalPaymentsCount']} · ${_dayAndMonth('${item['date']}')}',
                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                  ],
                ),
              ),
              SizedBox(width: space(3)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${formatNumberWithCommas(shown.amount)} ${shown.currency ?? ''}',
                      style: PoolatoTypography.vTitleSmall.copyWith(color: isPaid ? p.onSurfaceVariant : p.onSurface)),
                  SizedBox(height: space(1.5)),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                    decoration: BoxDecoration(color: pill.bg, borderRadius: BorderRadius.circular(999)),
                    child: Text(_statusText(item),
                        softWrap: false,
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: pill.fg)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
