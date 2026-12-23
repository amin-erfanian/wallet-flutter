// Port of components/view-component/transactions/filter/periodic-filter.component.vue:
// the period strip. The period's name in the middle (+ the status slot); the
// arrows (moving periods only) and a horizontal swipe (> 50px: right = next)
// move the period; a tap opens the other filters. It presses down while
// touched (0.98, 0.15s).
// The store it moves is [store]: the filter store, or the budget filter's.
import 'package:flutter/material.dart';

import '../../../../constants/jalaali_data.dart';
import '../../../../stores/filter/filter_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/js_values.dart';
import '../../../common/base/base_icon.dart';

/// dateIndication: the name of the filter's period.
String? periodDateIndication(Map<String, dynamic> filter) {
  final periodType = filter['periodType'] as Map? ?? const {};
  final key = periodType['key'];
  final date = filter['date'] as Map? ?? const {};
  final from = date['from'];
  final to = date['to'];
  if (key != 'lastSalary' && (!jsTruthy(from) || !jsTruthy(to))) return null;

  ({int day, int month, int year})? parse(Object? v) {
    if (v is! String || v.isEmpty) return null;
    final p = v.split('/').map(int.parse).toList();
    return (year: p[0], month: p[1], day: p[2]);
  }

  final start = parse(from);
  final end = parse(to);
  String monthName(int? month) => month == null ? 'undefined' : JALAALI_MONTH_NAMES[month - 1];

  switch (key) {
    case 'monthly':
      if (start!.day == 1) return '${monthName(start.month)} ${start.year}';
      return '${start.day} ${monthName(start.month)} - ${end!.day} ${monthName(end.month)}';
    case 'weekly':
      return '${start!.day} ${monthName(start.month)} - ${end!.day} ${monthName(end.month)}';
    case 'yearly':
      if (start!.day == 1) return 'سال ${start.year}';
      return '${start.day} ${monthName(start.month)} ${start.year} - ${end!.day} ${monthName(end.month)} ${end.year}';
    case 'lastSalary':
    case 'last7Days':
    case 'last30Days':
      return '${periodType['title']}';
    case 'fromStart':
      return 'همه تراکنش‌ها';
    default:
      return '$from - $to';
  }
}

class PeriodicFilter extends StatefulWidget {
  const PeriodicFilter({
    super.key,
    required this.filter,
    required this.store,
    this.onOpenOtherFilters,
    this.status,
    this.hasAnimation = true,
    this.hasShadow = true,
  });

  final Map<String, dynamic> filter;
  final PeriodStore store;

  /// other-filters:open
  final VoidCallback? onOpenOtherFilters;
  final Widget? status;
  final bool hasAnimation;

  /// false on the budget page (its boxes are flat)
  final bool hasShadow;

  @override
  State<PeriodicFilter> createState() => _PeriodicFilterState();
}

class _PeriodicFilterState extends State<PeriodicFilter> {
  static const double _swipeThreshold = 50;

  bool _isPressed = false;
  double _dragDx = 0;

  bool get _canMove => (widget.filter['periodType'] as Map?)?['canMoveSelection'] == true;

  void _selectPeriod(String direction) {
    final key = (widget.filter['periodType'] as Map?)?['key'];
    if (key == 'monthly') {
      widget.store.shiftMonthly(direction);
    } else if (key == 'weekly') {
      widget.store.shiftWeekly(direction);
    } else if (key == 'yearly') {
      widget.store.shiftYearly(direction);
    }
  }

  Widget _arrow(PoolatoColors p, String direction) => GestureDetector(
        key: ValueKey('period-$direction'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectPeriod(direction),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: space(2)),
          child: SizedBox(
            width: 32,
            height: 32,
            child: _canMove
                ? Transform.flip(
                    // the previous arrow (on the right) is mirrored
                    flipX: direction == 'previous',
                    child: BaseIcon('arrow-left', size: 32, color: p.textOnMain30),
                  )
                : null,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final indication = periodDateIndication(widget.filter);
    final narrow = MediaQuery.sizeOf(context).width <= 374;
    final pressed = widget.hasAnimation && _isPressed;
    return AnimatedScale(
      scale: pressed ? 0.98 : 1,
      duration: const Duration(milliseconds: 150),
      curve: Curves.ease,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        height: 60,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(8)),
          boxShadow: widget.hasAnimation && widget.hasShadow
              ? [
                  BoxShadow(
                    color: p['background-shadow'],
                    offset: Offset(0, pressed ? 1 : 2),
                    blurRadius: pressed ? 2 : 4,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            _arrow(p, 'previous'),
            Expanded(
              child: GestureDetector(
                key: const ValueKey('period-current'),
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _isPressed = true),
                onTapUp: (_) => setState(() => _isPressed = false),
                onTapCancel: () => setState(() => _isPressed = false),
                onTap: widget.onOpenOtherFilters,
                onHorizontalDragStart: (_) => setState(() {
                  _isPressed = true;
                  _dragDx = 0;
                }),
                onHorizontalDragUpdate: (details) => _dragDx += details.delta.dx,
                onHorizontalDragEnd: (_) {
                  setState(() => _isPressed = false);
                  if (_dragDx.abs() > _swipeThreshold && _canMove) {
                    _selectPeriod(_dragDx > 0 ? 'next' : 'previous');
                  }
                },
                onHorizontalDragCancel: () => setState(() => _isPressed = false),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      indication ?? '',
                      key: const ValueKey('period-indication'),
                      style: narrow
                          ? PoolatoTypography.caption.copyWith(color: p.textOnMain20)
                          : TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain20),
                    ),
                    if (widget.status != null) ...[const SizedBox(height: 2), widget.status!],
                  ],
                ),
              ),
            ),
            _arrow(p, 'next'),
          ],
        ),
      ),
    );
  }
}
