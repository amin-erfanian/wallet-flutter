// Port of views/tools/loan/loan.vue (route loan, /tools/loan): the loans
// page. The header (add, and the sort menu on the loans tab: the
// installments go by date) and the tabs stay put; only the tab's content
// scrolls. اقساط shows the installments month by month, تسهیلات the loans.
// A loan opens its page; an installment opens its sheet. ?displayType=loans
// opens on the loans tab (coming back from a loan's page).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/general/options.dart';
import '../../../components/view_component/tools/loan/installment_sheet.dart';
import '../../../components/view_component/tools/loan/installments_month.dart';
import '../../../components/view_component/tools/loan/loan_form_sheet.dart';
import '../../../components/view_component/tools/loan/loans_list.dart';
import '../../../constants/loan.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/loan/loan_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

const List<TabItem> _displayTabs = [
  (key: 'installments', label: 'اقساط'),
  (key: 'loans', label: 'تسهیلات'),
];

class LoanView extends ConsumerStatefulWidget {
  const LoanView({super.key, this.displayType});

  /// the route's ?displayType=
  final String? displayType;

  @override
  ConsumerState<LoanView> createState() => _LoanViewState();
}

class _LoanViewState extends ConsumerState<LoanView> {
  late String _displayType = widget.displayType == 'loans' ? 'loans' : 'installments';
  final GlobalKey<LoansListState> _loansListKey = GlobalKey();
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _setDisplayType(String type) {
    setState(() => _displayType = type);
    // the new tab starts at the top
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openInstallment(Object? loanId, int number) =>
      showInstallmentSheet(context, loanId: loanId, installmentNumber: number);

  void _openLoan(Rec loan) => context.pushNamed(RouteNames.loanDetail, pathParameters: {'id': '${loan['id']}'});

  // the cards slide to the new order
  void _handleMenuAction(String key) {
    if (!LOAN_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(loanProvider).sortMode) return;
    void setMode() => ref.read(loanProvider.notifier).setSortMode(key);
    final list = _loansListKey.currentState;
    if (list != null) {
      list.animateReorder(setMode);
    } else {
      setMode();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sortMode = ref.watch(loanProvider.select((s) => s.sortMode));
    final menuOptions = [
      OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
        for (final mode in LOAN_SORT_MODES.values)
          OptionItem(key: mode, text: LOAN_SORT_MODE_MAPPER[mode] ?? mode, icon: sortMode == mode ? 'tick' : null),
      ]),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          // header and tabs stay put; only the tab's content scrolls
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Column(
                children: [
                  BaseReturnHeader(
                    title: 'اقساط و تسهیلات',
                    returnPath: '/tools',
                    appendCorner: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BaseHeaderButton(
                          key: const ValueKey('loan-header-add'),
                          icon: 'add',
                          label: 'افزودن تسهیلات',
                          onPressed: () => showLoanFormSheet(context),
                        ),
                        // sorting is for the loans; the installments go by date
                        if (_displayType == 'loans') ...[
                          SizedBox(width: space(3)),
                          // matches the round header buttons
                          Options(
                            size: 40,
                            iconSize: 20,
                            triggerColor: p.surfaceContainer,
                            iconColor: p.onSurface,
                            hasShadow: true,
                            options: menuOptions,
                            onOptionClick: _handleMenuAction,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(3)),
                    child: BaseTabSwitcher(
                      key: const ValueKey('loan-tabs'),
                      tabs: _displayTabs,
                      value: _displayType,
                      // like the checks and notes pages' tabs
                      backgroundColor: p.onSurfaceVariant.withValues(alpha: 0.12),
                      onChanged: _setDisplayType,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(4)),
                  // the tabs fade into each other
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                    child: _displayType == 'installments'
                        ? InstallmentsMonth(
                            key: const ValueKey('installments'),
                            onOpenInstallment: (item) => _openInstallment(item['loanId'], item['currentPayment'] as int),
                          )
                        : LoansList(
                            key: _loansListKey,
                            onOpenLoan: _openLoan,
                            onOpenInstallment: _openInstallment,
                            onAddLoan: () => showLoanFormSheet(context),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
