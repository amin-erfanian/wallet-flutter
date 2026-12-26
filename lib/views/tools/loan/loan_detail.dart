// Port of views/tools/loan/loan-detail.vue: a loan's own page (route
// loan-detail, /tools/loan/:id). The header's ⋮ (edit, delete); a card with
// the remaining amount, progress and four numbers; the installments'
// timeline; its reminders (while installments are left); and the
// installments list: two paid ones before the first unpaid, then four more,
// with links for the earlier ones and for 20 more. A row or a step opens its
// installment. Toman and rial loans show in the main one of the two.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/view_component/reminder/reminders_field.dart';
import '../../../components/view_component/tools/loan/installment_sheet.dart';
import '../../../components/view_component/tools/loan/loan_card.dart' show LoanProgressBar;
import '../../../components/view_component/tools/loan/loan_form_sheet.dart';
import '../../../components/view_component/tools/loan/loan_timeline.dart';
import '../../../composables/use_main_currency.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/loan/loan_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/loan_overview_utilities.dart';
import '../../../utilities/reminder_utilities.dart';

// a few paid ones before the first unpaid, then a page of the rest
const int _earlierShown = 2;
const int _pageSize = 20;

class LoanDetailView extends ConsumerStatefulWidget {
  const LoanDetailView({super.key, required this.loanId});

  final String loanId;

  @override
  ConsumerState<LoanDetailView> createState() => _LoanDetailViewState();
}

class _LoanDetailViewState extends ConsumerState<LoanDetailView> {
  bool _showAllEarlier = false;
  int _laterLimit = 4;

  @override
  void didUpdateWidget(LoanDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // another loan's page opened in place starts its list over
    if (oldWidget.loanId != widget.loanId) {
      _showAllEarlier = false;
      _laterLimit = 4;
    }
  }

  // back to the loans tab, also when the page was opened directly
  void _goBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.goNamed(RouteNames.loan, queryParameters: const {'displayType': 'loans'});
    }
  }

  void _openInstallment(int number) => showInstallmentSheet(context, loanId: widget.loanId, installmentNumber: number);

  Future<void> _openMenu(Rec loan) async {
    final p = context.palette;
    final action = await showPoolatoSheet<String>(
      context,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) {
        Widget item(String key, String icon, String text, Color color) => GestureDetector(
              key: ValueKey('loan-menu-$key'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(sheetContext).pop(key),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(2)),
                child: Row(
                  children: [
                    BaseIcon(icon, size: 22, color: color),
                    SizedBox(width: space(3)),
                    Text(text, style: PoolatoTypography.bodyLarge.copyWith(color: color)),
                  ],
                ),
              ),
            );
        return Padding(
          padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), space(6)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              item('edit', 'edit', 'ویرایش تسهیلات', p.onSurface),
              item('delete', 'trash-bin', 'حذف تسهیلات', p.error),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      final result = await showLoanFormSheet(context, existingLoan: {...loan});
      if (result == LoanFormResult.deleted && mounted) _goBack();
    } else if (action == 'delete') {
      await showConfirmationModal(
        context,
        variant: ConfirmationVariant.danger,
        title: 'آیا نسبت به حذف تسهیلات اطمینان دارین؟',
        hint: 'در صورت تایید تسهیلات برای همیشه حذف خواهد شد، درحالی که تراکنش‌های آن باقی خواهند ماند.',
        confirmText: 'حذف کن!',
        cancelText: 'نه! بیخیال',
        onConfirm: () async {
          await ref.read(loanProvider.notifier).deleteLoan(loan);
          if (mounted) _goBack();
        },
      );
    }
  }

  String _statusText(LoanInstallment item) {
    if (item.status == 'paid') {
      return jsTruthy(item.paidAt)
          ? 'پرداخت شد · ${formatJalaaliFullDate('${item.paidAt}', showDayName: false, showYear: false)}'
          : 'پرداخت شد';
    }
    if (item.status == 'overdue') return '${-item.days} روز دیرکرد';
    if (item.status == 'today') return 'امروز';
    return '${item.days} روز دیگر';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final loan = ref.watch(loanProvider.select((s) => s.loanById(widget.loanId)));
    final main = ref.watch(mainCurrencyProvider);

    final header = BaseReturnHeader(
      title: jsTruthy(loan?['title']) ? '${loan!['title']}' : 'تسهیلات',
      onReturn: _goBack,
      appendCorner: loan == null
          ? null
          : BaseHeaderButton(
              key: const ValueKey('loan-detail-menu'),
              icon: 'dots',
              label: 'گزینه‌های بیشتر: ویرایش، حذف',
              onPressed: () => _openMenu(loan),
            ),
    );

    if (loan == null) {
      return ColoredBox(
        color: p.surface,
        child: Column(
          children: [
            header,
            Padding(
              padding: EdgeInsets.only(top: space(16)),
              child: Column(
                children: [
                  Text('این تسهیلات پیدا نشد.', style: TextStyle(fontFamily: kFontFamily, color: p.onSurfaceVariant)),
                  SizedBox(height: space(3)),
                  BaseButton(variant: ButtonVariant.tonal, onPressed: _goBack, child: const Text('بازگشت')),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final summary = summarizeLoan(loan);
    num inMain(Object? amount) => main.mainUnitAmount(amount, loan['currency']);
    final shownCurrency = '${main.mainUnitOf(loan['currency']) ?? ''}';
    final loanColor = p.iconOrPrimary(loan['color']);
    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);

    final firstUnpaidIndex =
        summary.nextUnpaid != null ? summary.nextUnpaid!.number - 1 : summary.installments.length;
    final startIndex = _showAllEarlier ? 0 : (firstUnpaidIndex - _earlierShown).clamp(0, 1 << 30);
    final endIndex = (firstUnpaidIndex + _laterLimit).clamp(0, summary.installments.length);
    final visible = startIndex < endIndex ? summary.installments.sublist(startIndex, endIndex) : <LoanInstallment>[];
    final hiddenEarlierCount = startIndex;
    final hiddenLaterCount = summary.installments.length - endIndex;

    BoxDecoration card() => BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4)));

    Widget kv(String label, String value, {Color? color, required String key}) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
            decoration: BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(space(3))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                Text(value, key: ValueKey(key), style: PoolatoTypography.vTitleSmall.copyWith(color: color ?? p.onSurface)),
              ],
            ),
          ),
        );

    final counterpartyName = (loan['counterparty'] as Map?)?['name'];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          header,
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(24)),
                  children: [
                    Container(
                      padding: EdgeInsets.all(space(4)),
                      decoration: card(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                alignment: Alignment.center,
                                decoration:
                                    BoxDecoration(shape: BoxShape.circle, color: loanColor.withValues(alpha: 0.12)),
                                child: BaseIcon(jsTruthy(loan['icon']) ? '${loan['icon']}' : 'miscellaneous',
                                    size: 24, color: loanColor),
                              ),
                              SizedBox(width: space(3)),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(jsTruthy(counterpartyName) ? 'مانده · $counterpartyName' : 'مانده', style: muted),
                                    Text.rich(
                                      TextSpan(children: [
                                        TextSpan(text: formatNumberWithCommas(jsNum(inMain(summary.remainingAmount)))),
                                        TextSpan(
                                          text: ' $shownCurrency',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                                        ),
                                      ]),
                                      key: const ValueKey('loan-detail-remaining'),
                                      style: TextStyle(
                                          fontFamily: kFontFamily,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          height: 32 / 22,
                                          color: p.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: space(3)),
                              Container(
                                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                                decoration:
                                    BoxDecoration(color: p['error-container'], borderRadius: BorderRadius.circular(999)),
                                child: Text('پرداختی',
                                    style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.error)),
                              ),
                            ],
                          ),
                          SizedBox(height: space(3.5)),
                          LoanProgressBar(percent: summary.percent, height: 8),
                          SizedBox(height: space(1.5)),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${summary.paidCount} از ${summary.totalCount} قسط پرداخت شده - ${summary.remainingCount} قسط مانده',
                                  style: muted,
                                ),
                              ),
                              SizedBox(width: space(2)),
                              Text('${summary.percent}٪',
                                  style: muted.copyWith(fontWeight: FontWeight.w700, color: p['on-success-container'])),
                            ],
                          ),
                          SizedBox(height: space(3.5)),
                          Row(children: [
                            kv('کل بازپرداخت', formatNumberWithCommas(jsNum(inMain(summary.totalAmount))), key: 'loan-detail-total'),
                            SizedBox(width: space(2)),
                            kv(getInstallmentLabel(loan), formatNumberWithCommas(jsNum(inMain(loan['amount']))),
                                key: 'loan-detail-installment'),
                          ]),
                          SizedBox(height: space(2)),
                          Row(children: [
                            kv('پرداخت‌شده', formatNumberWithCommas(jsNum(inMain(summary.paidAmount))),
                                color: p['on-success-container'], key: 'loan-detail-paid'),
                            SizedBox(width: space(2)),
                            kv('باقیمانده', formatNumberWithCommas(jsNum(inMain(summary.remainingAmount))),
                                color: p.error, key: 'loan-detail-left'),
                          ]),
                          if (jsTruthy(loan['description'])) ...[
                            SizedBox(height: space(3.5)),
                            Text('${loan['description']}', style: muted),
                          ],
                        ],
                      ),
                    ),
                    if (summary.installments.isNotEmpty) ...[
                      SizedBox(height: space(3)),
                      Container(
                        padding: EdgeInsets.symmetric(vertical: space(4)),
                        decoration: card(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: space(4)),
                              child: Text('خط زمانی اقساط',
                                  style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                            ),
                            SizedBox(height: space(3)),
                            // scrolls sideways under the card's padding, edge to edge
                            LoanTimeline(
                              installments: summary.installments,
                              padding: EdgeInsets.symmetric(horizontal: space(4)),
                              onSelect: _openInstallment,
                            ),
                          ],
                        ),
                      ),
                    ],
                    // a paid-off loan has nothing left to remind of
                    if (summary.remainingCount > 0) ...[
                      SizedBox(height: space(3)),
                      RemindersCard(
                        target: {'type': 'loan', 'id': loan['id']},
                        subtitle: getLoanReminderSubtitle(loan),
                        hint: 'هر یادآور برای همه قسط‌های پرداخت‌نشده تکرار می‌شود.',
                        dueNoun: 'هر قسط',
                      ),
                    ],
                    SizedBox(height: space(3) + space(2)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: space(1)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('اقساط', style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                          if (hiddenEarlierCount > 0)
                            GestureDetector(
                              key: const ValueKey('loan-detail-earlier'),
                              onTap: () => setState(() => _showAllEarlier = true),
                              child: Text('نمایش $hiddenEarlierCount قسط پرداخت‌شده قبلی',
                                  style: PoolatoTypography.bodySmall
                                      .copyWith(fontWeight: FontWeight.w500, color: p['on-primary-container'])),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: space(3)),
                    for (var i = 0; i < visible.length; i++) ...[
                      if (i > 0) SizedBox(height: space(2)),
                      _installmentItem(p, visible[i], inMain),
                    ],
                    if (hiddenLaterCount > 0)
                      GestureDetector(
                        key: const ValueKey('loan-detail-more'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _laterLimit += _pageSize),
                        child: Padding(
                          padding: EdgeInsets.all(space(2.5)),
                          child: Text(
                            'نمایش ${hiddenLaterCount < _pageSize ? hiddenLaterCount : _pageSize} قسط بعدی',
                            textAlign: TextAlign.center,
                            style: PoolatoTypography.bodyMedium
                                .copyWith(fontWeight: FontWeight.w500, color: p['on-primary-container']),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _installmentItem(PoolatoColors p, LoanInstallment item, num Function(Object?) inMain) {
    final status = item.status;
    final accent = switch (status) {
      'overdue' => p.error,
      'today' => p['on-info-container'],
      _ => null,
    };
    final isPaid = status == 'paid';
    final numberBackground = isPaid ? p['success-container'] : accent;
    final numberBorder = isPaid ? p['success-container'] : (accent ?? p['surface-outline-variant']);
    final numberColor = isPaid ? p['on-success-container'] : (accent != null ? Colors.white : p.onSurface);
    final dateColor = isPaid ? p.onSurfaceVariant : p.onSurface;

    return GestureDetector(
      key: ValueKey('loan-installment-${item.number}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openInstallment(item.number),
      child: Container(
        padding: EdgeInsets.all(space(3)),
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(3)),
          border: Border.all(color: accent ?? Colors.transparent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: numberBackground,
                    border: Border.all(color: numberBorder),
                  ),
                  child: Text('${item.number}',
                      style: TextStyle(fontFamily: kFontFamily, fontSize: 12, fontWeight: FontWeight.w500, color: numberColor)),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formatJalaaliFullDate(item.date, showDayName: false),
                          style: PoolatoTypography.vTitleSmall.copyWith(color: dateColor)),
                      Text(_statusText(item),
                          style: PoolatoTypography.bodySmall.copyWith(
                            fontWeight: accent != null ? FontWeight.w500 : null,
                            color: accent ?? p.onSurfaceVariant,
                          )),
                    ],
                  ),
                ),
                SizedBox(width: space(3)),
                Text(formatNumberWithCommas(jsNum(inMain(item.amount))),
                    style: PoolatoTypography.vTitleSmall.copyWith(color: dateColor)),
              ],
            ),
            if (status == 'overdue' || status == 'today') ...[
              SizedBox(height: space(3)),
              BaseButton(
                key: ValueKey('loan-installment-pay-${item.number}'),
                isBlock: true,
                onPressed: () => _openInstallment(item.number),
                child: const Text('پرداخت'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
