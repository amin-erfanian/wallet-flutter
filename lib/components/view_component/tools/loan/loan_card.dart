// Port of components/view-component/tools/loan/loan-card.vue: a loan on the
// loans tab: its icon, title, bank and status pill; the remaining amount and
// the installment; a progress bar (green on every palette); and its
// timeline, where a step opens its installment instead of the loan. Toman
// and rial loans show in the main one of the two.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/loan_overview_utilities.dart';
import '../../../common/base/base_icon.dart';
import 'loan_timeline.dart';

/// The status pill's colours by its tone.
({Color background, Color foreground}) loanPillColors(PoolatoColors p, String tone) => switch (tone) {
      'error' => (background: p['error-container'], foreground: p.error),
      'info' => (background: p['info-container'], foreground: p['on-info-container']),
      'success' => (background: p['success-container'], foreground: p['on-success-container']),
      _ => (background: p.surfaceContainerHigh, foreground: p.onSurfaceVariant),
    };

class LoanStatusPillView extends StatelessWidget {
  const LoanStatusPillView({super.key, required this.pill});
  final LoanStatusPill pill;

  @override
  Widget build(BuildContext context) {
    final colors = loanPillColors(context.palette, pill.tone);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
      decoration: BoxDecoration(color: colors.background, borderRadius: BorderRadius.circular(999)),
      child: Text(pill.text,
          softWrap: false,
          style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: colors.foreground)),
    );
  }
}

/// The 6px progress bar of the loan cards and pages (green on every palette).
class LoanProgressBar extends StatelessWidget {
  const LoanProgressBar({super.key, required this.percent, this.height = 6});
  final num percent;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: p.surfaceContainerHigh)),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: (percent / 100).clamp(0.0, 1.0).toDouble(),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.success, borderRadius: BorderRadius.circular(999)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoanCard extends ConsumerWidget {
  const LoanCard({
    super.key,
    required this.loan,
    this.showDragHandle = false,
    this.dragHandle,
    required this.onOpenLoan,
    required this.onOpenInstallment,
  });

  final Map<String, dynamic> loan;
  final bool showDragHandle;

  /// wraps the drag icon (a ReorderableDragStartListener in manual order)
  final Widget Function(Widget icon)? dragHandle;
  final ValueChanged<Map<String, dynamic>> onOpenLoan;

  /// { loanId, currentPayment }
  final void Function(Object? loanId, int number) onOpenInstallment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final summary = summarizeLoan(loan);
    final main = ref.watch(mainCurrencyProvider);
    // a toman loan shows rial when rial is the main currency, and back
    num inMain(Object? amount) => main.mainUnitAmount(amount, loan['currency']);
    final shownCurrency = '${main.mainUnitOf(loan['currency']) ?? ''}';
    final loanColor = p.iconOrPrimary(loan['color']);
    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final isOverdue = summary.nextUnpaid?.status == 'overdue';
    final counterpartyName = (loan['counterparty'] as Map?)?['name'];
    const handleDuration = Duration(milliseconds: 250);
    final rowPadding = EdgeInsets.symmetric(horizontal: space(3.5));

    Widget dragIcon = BaseIcon('drag', size: 22, color: p.textOnMain30);
    if (dragHandle != null) dragIcon = dragHandle!(dragIcon);

    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey('loan-card-${loan['id']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onOpenLoan(loan),
        child: Container(
          // the rows are padded; the timeline scrolls sideways under the
          // card's padding, edge to edge
          padding: EdgeInsets.symmetric(vertical: space(3.5)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(4)),
            border: Border.all(color: isOverdue ? p.error.withValues(alpha: 0.35) : Colors.transparent),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: rowPadding,
                child: Row(
                  children: [
                    // the manual order's handle; collapsed, so showing/hiding
                    // it slides the row instead of jumping
                    AnimatedContainer(
                      duration: handleDuration,
                      curve: Curves.ease,
                      width: showDragHandle ? 22 + space(3) : 0,
                      child: AnimatedOpacity(
                        duration: handleDuration,
                        opacity: showDragHandle ? 1 : 0,
                        child: UnconstrainedBox(
                          constrainedAxis: Axis.vertical,
                          alignment: AlignmentDirectional.centerStart,
                          clipBehavior: Clip.hardEdge,
                          child: Padding(padding: EdgeInsetsDirectional.only(end: space(3)), child: dragIcon),
                        ),
                      ),
                    ),
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: loanColor.withValues(alpha: 0.12)),
                      child: BaseIcon(jsTruthy(loan['icon']) ? '${loan['icon']}' : 'miscellaneous',
                          size: 20, color: loanColor),
                    ),
                    SizedBox(width: space(3)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${loan['title'] ?? ''}',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                          if (jsTruthy(counterpartyName)) Text('$counterpartyName', style: muted),
                        ],
                      ),
                    ),
                    SizedBox(width: space(3)),
                    LoanStatusPillView(pill: summary.statusPill),
                  ],
                ),
              ),
              SizedBox(height: space(3)),
              Padding(
                padding: rowPadding,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('مانده', style: muted),
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(text: formatNumberWithCommas(jsNum(inMain(summary.remainingAmount)))),
                              TextSpan(
                                text: ' $shownCurrency',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                              ),
                            ]),
                            key: ValueKey('loan-remaining-${loan['id']}'),
                            style: TextStyle(
                                fontFamily: kFontFamily,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                height: 26 / 18,
                                color: p.onSurface),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: space(2)),
                    Text('${getInstallmentLabel(loan)} ${formatNumberWithCommas(jsNum(inMain(loan['amount'])))}',
                        style: muted),
                  ],
                ),
              ),
              SizedBox(height: space(3)),
              Padding(padding: rowPadding, child: LoanProgressBar(percent: summary.percent)),
              SizedBox(height: space(1.5)),
              Padding(
                padding: rowPadding,
                child: DefaultTextStyle(
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${summary.paidCount} از ${summary.totalCount} قسط پرداخت شده'),
                      Text('${summary.percent}٪', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
              if (summary.installments.isNotEmpty) ...[
                SizedBox(height: space(3)),
                // a step opens its installment, not the loan
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: p['surface-outline-variant']))),
                  child: LoanTimeline(
                    installments: summary.installments,
                    padding: EdgeInsets.fromLTRB(space(3.5), space(3), space(3.5), 0),
                    onSelect: (number) => onOpenInstallment(loan['id'], number),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
