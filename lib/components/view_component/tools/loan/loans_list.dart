// Port of components/view-component/tools/loan/loans-list.vue: the loans tab.
// A summary (what's left to pay per currency, toman and rial as the main one
// of the two; a ring with the paid share; active loans and overdue
// installments), the active loans in the chosen order (dragged by their
// handle in manual order), and the settled ones behind a link. Changing the
// order slides the cards to their new places (FLIP, [LoansListState.animateReorder]).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/loan.dart';
import '../../../../stores/loan/loan_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/loan_overview_utilities.dart';
import '../../../common/base/base_button.dart';
import '../../../shared/summary_ring.dart';
import 'loan_card.dart';

typedef LoanEntry = ({Rec loan, LoanSummary summary});

// Loans have no creation date of their own, their ObjectId holds it
int loanCreatedAt(Rec loan) {
  final id = '${loan['id'] ?? ''}';
  if (id.length < 8) return 0;
  final seconds = int.tryParse(id.substring(0, 8), radix: 16);
  return seconds == null ? 0 : seconds * 1000;
}

num _days(LoanEntry e) => e.summary.nextUnpaid?.days ?? double.infinity;
int _sign(num v) => v > 0 ? 1 : (v < 0 ? -1 : 0);
int _byNearestDue(LoanEntry a, LoanEntry b) {
  final da = _days(a), db = _days(b);
  if (da == db) return 0;
  return _sign(da - db);
}

int _byCreationDesc(LoanEntry a, LoanEntry b) => _sign(loanCreatedAt(b.loan) - loanCreatedAt(a.loan));
int _byRemaining(LoanEntry a, LoanEntry b) => _sign(a.summary.remainingAmount - b.summary.remainingAmount);
num _index(Rec loan) {
  final n = jsNumber(loan['index'] ?? 0);
  return n.isNaN ? 0 : n;
}

int _or(int a, int Function() b) => a != 0 ? a : b();

// each one ties on the soonest installment
final Map<String, int Function(LoanEntry, LoanEntry)> _comparers = {
  LOAN_SORT_MODES['NEAREST_DUE']!: (a, b) => _or(_byNearestDue(a, b), () => _byCreationDesc(a, b)),
  LOAN_SORT_MODES['REMAINING_DESC']!: (a, b) => _or(_byRemaining(b, a), () => _byNearestDue(a, b)),
  LOAN_SORT_MODES['REMAINING_ASC']!: (a, b) => _or(_byRemaining(a, b), () => _byNearestDue(a, b)),
  LOAN_SORT_MODES['CLOSEST_TO_DONE']!: (a, b) =>
      _or(a.summary.remainingCount - b.summary.remainingCount, () => _byNearestDue(a, b)),
  LOAN_SORT_MODES['CREATED']!: _byCreationDesc,
  LOAN_SORT_MODES['MANUAL']!: (a, b) => _or(_sign(_index(a.loan) - _index(b.loan)), () => _byCreationDesc(a, b)),
};

/// The loans in [sortMode]'s order (a stable sort, like the JS one).
List<Rec> sortLoanEntries(List<LoanEntry> entries, String sortMode) {
  final compare = _comparers[sortMode] ?? _comparers[LOAN_SORT_MODES['NEAREST_DUE']!]!;
  final indexed = [for (var i = 0; i < entries.length; i++) (i, entries[i])]
    ..sort((x, y) => _or(compare(x.$2, y.$2), () => x.$1 - y.$1));
  return [for (final e in indexed) e.$2.loan];
}

class LoansList extends ConsumerStatefulWidget {
  const LoansList({super.key, required this.onOpenLoan, required this.onOpenInstallment, required this.onAddLoan});

  final ValueChanged<Rec> onOpenLoan;
  final void Function(Object? loanId, int number) onOpenInstallment;
  final VoidCallback onAddLoan;

  @override
  ConsumerState<LoansList> createState() => LoansListState();
}

class LoansListState extends ConsumerState<LoansList> with SingleTickerProviderStateMixin {
  // Shown/hidden only once the loans finished moving to the new order, so
  // the handle doesn't shift the cards sideways mid-animation
  static const int _reorderAnimationMs = 500;
  // a pause after the cards settle, before the handle moves
  static const int _handleDelayMs = _reorderAnimationMs + 300;

  bool _showFinished = false;
  late bool _showDragHandle = ref.read(loanProvider).sortMode == LOAN_SORT_MODES['MANUAL'];
  Timer? _dragHandleTimer;

  // the dragged order, shown until the store has the new indexes
  List<Rec>? _draggedActive;
  List<Rec>? _draggedFinished;

  final Map<Object?, GlobalKey> _cardKeys = {};
  Map<Object?, double> _flipOffsets = {};
  late final AnimationController _flip =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _reorderAnimationMs));

  @override
  void dispose() {
    _dragHandleTimer?.cancel();
    _flip.dispose();
    super.dispose();
  }

  GlobalKey _cardKey(Object? id) => _cardKeys.putIfAbsent(id, GlobalKey.new);

  double? _topOf(Object? id) {
    final box = _cardKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  /// Slides the loans from their old places to the new order (FLIP); the
  /// page's ⋮ menu calls it around a sort change.
  void animateReorder(VoidCallback reorder) {
    final oldTops = {for (final id in _cardKeys.keys) id: _topOf(id)};
    reorder();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final offsets = <Object?, double>{};
      for (final id in _cardKeys.keys) {
        final oldTop = oldTops[id];
        final newTop = _topOf(id);
        if (oldTop == null || newTop == null || oldTop == newTop) continue;
        offsets[id] = oldTop - newTop;
      }
      if (offsets.isEmpty) return;
      setState(() => _flipOffsets = offsets);
      _flip.forward(from: 0);
    });
  }

  // A list is dragged on its own (active or settled): its loans take the
  // places they had in the whole manual order, the others stay, and the
  // whole order is saved
  Future<void> _saveManualOrder(List<Rec> dragged, {required bool finished}) async {
    final loans = ref.read(loanProvider).loans;
    final draggedIds = {for (final loan in dragged) loan['id']};
    final rest = [...dragged];
    final byIndex = [for (var i = 0; i < loans.length; i++) (i, loans[i])]
      ..sort((x, y) => _or(_sign(_index(x.$2) - _index(y.$2)),
          () => _or(_sign(loanCreatedAt(y.$2) - loanCreatedAt(x.$2)), () => x.$1 - y.$1)));
    final order = [for (final e in byIndex) draggedIds.contains(e.$2['id']) ? rest.removeAt(0) : e.$2];
    setState(() => finished ? _draggedFinished = dragged : _draggedActive = dragged);
    try {
      await ref.read(loanProvider.notifier).reorderLoans(order);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _draggedActive = null;
          _draggedFinished = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(loanProvider);
    final isManualSort = state.sortMode == LOAN_SORT_MODES['MANUAL'];
    ref.listen(loanProvider.select((s) => s.sortMode == LOAN_SORT_MODES['MANUAL']), (_, active) {
      _dragHandleTimer?.cancel();
      _dragHandleTimer = Timer(const Duration(milliseconds: _handleDelayMs), () {
        if (mounted) setState(() => _showDragHandle = active);
      });
    });

    final loans = state.loans;
    if (loans.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: space(16)),
        child: Column(
          children: [
            Text('هنوز تسهیلاتی اضافه نکرده‌اید.',
                textAlign: TextAlign.center, style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
            SizedBox(height: space(3)),
            BaseButton(
              key: const ValueKey('loans-empty-add'),
              variant: ButtonVariant.tonal,
              onPressed: widget.onAddLoan,
              child: const Text('افزودن تسهیلات'),
            ),
          ],
        ),
      );
    }

    final summaries = [for (final loan in loans) (loan: loan, summary: summarizeLoan(loan))];
    final activeEntries = [for (final e in summaries) if (!e.summary.isFinished) e];
    final activeLoans = _draggedActive ?? sortLoanEntries(activeEntries, state.sortMode);
    final finishedLoans =
        _draggedFinished ?? sortLoanEntries([for (final e in summaries) if (e.summary.isFinished) e], state.sortMode);
    final main = ref.watch(mainCurrencyProvider);

    return Padding(
      // room to scroll the last card above the bottom navigation
      padding: EdgeInsets.only(bottom: space(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (activeEntries.isNotEmpty) ...[
            _summary(p, activeEntries, main),
            SizedBox(height: space(3)),
          ],
          _section(
            p,
            'فعال',
            activeLoans.length,
            trailing: finishedLoans.isNotEmpty
                ? GestureDetector(
                    key: const ValueKey('loans-toggle-finished'),
                    onTap: () => setState(() => _showFinished = !_showFinished),
                    child: Text(
                      '${_showFinished ? 'پنهان کردن تسویه شده‌ها' : 'نمایش تسویه‌شده‌ها'} (${finishedLoans.length})',
                      style: PoolatoTypography.bodySmall
                          .copyWith(fontWeight: FontWeight.w500, color: p['on-primary-container']),
                    ),
                  )
                : null,
          ),
          SizedBox(height: space(3)),
          _cards(activeLoans, isManualSort, finished: false),
          if (activeLoans.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: space(4)),
              child: Text('همه‌ی تسهیلات‌تان تسویه شده‌اند.',
                  textAlign: TextAlign.center, style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
            ),
          if (_showFinished) ...[
            SizedBox(height: space(3)),
            _section(p, 'تسویه‌شده', finishedLoans.length),
            SizedBox(height: space(3)),
            _cards(finishedLoans, isManualSort, finished: true),
          ],
        ],
      ),
    );
  }

  Widget _section(PoolatoColors p, String title, int count, {Widget? trailing}) => Padding(
        padding: EdgeInsets.fromLTRB(space(1), space(1.5), space(1), 0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                SizedBox(width: space(2)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(color: p['surface-outline-variant'], borderRadius: BorderRadius.circular(999)),
                  child: Text('$count',
                      style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                ),
              ],
            ),
            ?trailing,
          ],
        ),
      );

  Widget _card(Rec loan, int index, bool isManualSort) {
    final id = loan['id'];
    final offset = (_flipOffsets[id] ?? 0) * (1 - Curves.ease.transform(_flip.value));
    return Padding(
      key: ValueKey(id),
      padding: EdgeInsets.only(bottom: space(3)),
      child: Transform.translate(
        offset: Offset(0, _flip.isAnimating ? offset : 0),
        child: KeyedSubtree(
          key: _cardKey(id),
          child: LoanCard(
            loan: loan,
            showDragHandle: _showDragHandle,
            dragHandle: isManualSort
                ? (icon) => ReorderableDragStartListener(index: index, enabled: _showDragHandle, child: icon)
                : null,
            onOpenLoan: widget.onOpenLoan,
            onOpenInstallment: widget.onOpenInstallment,
          ),
        ),
      ),
    );
  }

  Widget _cards(List<Rec> loans, bool isManualSort, {required bool finished}) {
    if (loans.isEmpty) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _flip,
      builder: (context, _) {
        if (!isManualSort) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (var i = 0; i < loans.length; i++) _card(loans[i], i, false)],
          );
        }
        // by hand: dragged by the card's handle
        return ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          buildDefaultDragHandles: false,
          itemCount: loans.length,
          proxyDecorator: (child, index, animation) =>
              Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
          onReorderItem: (oldIndex, newIndex) {
            final reordered = [...loans];
            final moved = reordered.removeAt(oldIndex);
            reordered.insert(newIndex, moved);
            _saveManualOrder(reordered, finished: finished);
          },
          itemBuilder: (context, index) => _card(loans[index], index, true),
        );
      },
    );
  }

  // loans may use different currencies: one set of totals for each; toman
  // and rial loans count as the main one of the two, in its unit
  Widget _summary(PoolatoColors p, List<LoanEntry> activeEntries, MainCurrency main) {
    final totals = <String, ({num remaining, num paid, num total})>{};
    for (final e in activeEntries) {
      num inMain(num amount) => main.mainUnitAmount(amount, e.loan['currency']);
      final currency = '${main.mainUnitOf(e.loan['currency'])}';
      final row = totals[currency] ?? (remaining: 0, paid: 0, total: 0);
      totals[currency] = (
        remaining: row.remaining + inMain(e.summary.remainingAmount),
        paid: row.paid + inMain(e.summary.paidAmount),
        total: row.total + inMain(e.summary.totalAmount),
      );
    }

    // by amount in one currency; across currencies amounts don't add up, so
    // by installments
    int paidPercent;
    if (totals.length == 1) {
      final row = totals.values.first;
      paidPercent = jsTruthy(row.total) ? jsRound(row.paid / row.total * 100).toInt() : 0;
    } else {
      final total = activeEntries.fold<int>(0, (s, e) => s + e.summary.totalCount);
      final paid = activeEntries.fold<int>(0, (s, e) => s + e.summary.paidCount);
      paidPercent = total > 0 ? jsRound(paid / total * 100).toInt() : 0;
    }
    final overdueCount = activeEntries.fold<int>(
        0, (s, e) => s + e.summary.installments.where((i) => i.status == 'overdue').length);

    final onContainer = p['on-primary-container'];
    final caption = PoolatoTypography.bodySmall.copyWith(color: onContainer);

    Widget tile(String label, String value, {bool late = false}) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(2.5)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                Text(value, style: PoolatoTypography.vTitleSmall.copyWith(color: late ? p.error : p.onSurface)),
              ],
            ),
          ),
        );

    return Container(
      key: const ValueKey('loans-summary'),
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p['primary-container'], borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مانده کل پرداختی', style: caption),
                    for (final entry in totals.entries) ...[
                      SizedBox(height: space(0.5)),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: formatNumberWithCommas(jsNum(entry.value.remaining))),
                          TextSpan(
                              text: ' ${entry.key}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                        ]),
                        style: TextStyle(
                            fontFamily: kFontFamily, fontSize: 22, fontWeight: FontWeight.w700, height: 32 / 22, color: p.onSurface),
                      ),
                      SizedBox(height: space(0.5)),
                      Text(
                        '${formatNumberWithCommas(jsNum(entry.value.paid))} از ${formatNumberWithCommas(jsNum(entry.value.total))} پرداخت‌شده',
                        style: caption,
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: space(4)),
              SummaryRing(
                percent: paidPercent,
                color: p.success,
                holeColor: p['primary-container'],
                label: 'پرداخت',
                semanticsLabel: '$paidPercent درصد پرداخت شده',
              ),
            ],
          ),
          SizedBox(height: space(3.5)),
          Row(
            children: [
              tile('وام فعال', '${activeEntries.length}'),
              SizedBox(width: space(2)),
              tile('قسط معوق', '$overdueCount', late: overdueCount > 0),
            ],
          ),
        ],
      ),
    );
  }
}
