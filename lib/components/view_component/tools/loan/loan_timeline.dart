// Port of components/view-component/tools/loan/loan-timeline.vue: a loan's
// installments as steps on a line that scrolls sideways (a tick when paid,
// ! when overdue, a clock today, else its number), each with its day, month
// and year. It starts with the current step (the first unpaid one, or the
// last once all are paid) in its middle. [onSelect] makes each step a button
// that hands back its number.
import 'package:flutter/material.dart';

import '../../../../constants/jalaali_data.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/loan_overview_utilities.dart';
import '../../../common/base/base_icon.dart';

const double _stepWidth = 64;

class LoanTimeline extends StatefulWidget {
  const LoanTimeline({super.key, required this.installments, this.onSelect, this.padding = EdgeInsets.zero});

  /// from getLoanInstallments: every installment, in order
  final List<LoanInstallment> installments;
  final ValueChanged<int>? onSelect;
  final EdgeInsets padding;

  @override
  State<LoanTimeline> createState() => _LoanTimelineState();
}

class _LoanTimelineState extends State<LoanTimeline> {
  final ScrollController _controller = ScrollController();

  String _dayAndMonth(String date) {
    final parts = date.split('/').map((p) => int.tryParse(p) ?? 0).toList();
    final month = parts.length > 1 ? parts[1] : 0;
    final day = parts.length > 2 ? parts[2] : 0;
    final name = month >= 1 && month <= 12 ? JALAALI_MONTH_NAMES[month - 1] : 'undefined';
    return '$day $name';
  }

  // moves the track itself, not the page, so the current step sits in its middle
  void _centerCurrent() {
    if (!_controller.hasClients || widget.installments.isEmpty) return;
    var index = widget.installments.indexWhere((i) => !i.isPaid);
    if (index < 0) index = widget.installments.length - 1;
    final viewport = _controller.position.viewportDimension;
    final target = widget.padding.left + index * _stepWidth + _stepWidth / 2 - viewport / 2;
    _controller.jumpTo(target.clamp(0, _controller.position.maxScrollExtent));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerCurrent());
  }

  @override
  void didUpdateWidget(LoanTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    // another loan in the same place starts at its own current step
    if (oldWidget.installments.length != widget.installments.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _centerCurrent());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final steps = widget.installments;
    return SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      padding: widget.padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < steps.length; index++) _step(p, steps, index),
        ],
      ),
    );
  }

  Widget _step(PoolatoColors p, List<LoanInstallment> steps, int index) {
    final step = steps[index];
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    const white = Color(0xFFFFFFFF);
    final dotColor = switch (step.status) {
      'paid' => p.success,
      'overdue' => p.error,
      'today' => p['on-info-container'],
      _ => p.surfaceContainer,
    };
    final filled = step.status != 'upcoming';
    final dateColor = switch (step.status) {
      'overdue' => p.error,
      'today' => p['on-info-container'],
      _ => p.onSurfaceVariant,
    };
    final dateWeight = step.status == 'overdue' || step.status == 'today' ? FontWeight.w700 : FontWeight.w400;

    final dot = Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dotColor,
        border: filled ? null : Border.all(color: p['surface-outline-variant'], width: 2),
      ),
      child: switch (step.status) {
        'paid' => const BaseIcon('tick', size: 14, color: white),
        'overdue' => const Text('!',
            style: TextStyle(fontFamily: kFontFamily, fontSize: 14, fontWeight: FontWeight.w700, color: white)),
        'today' => const BaseIcon('clock.outline', size: 14, color: white),
        _ => Text('${step.number}',
            style: TextStyle(
                fontFamily: kFontFamily, fontSize: 11, fontWeight: FontWeight.w700, height: 14 / 11, color: p.onSurfaceVariant)),
      },
    );

    final content = SizedBox(
      width: _stepWidth,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // from the previous step's dot to this one (rtl: the previous is right)
          if (index > 0)
            Positioned(
              top: 11,
              left: isRtl ? _stepWidth / 2 : -_stepWidth / 2,
              width: _stepWidth,
              height: 2,
              child: ColoredBox(color: steps[index - 1].isPaid ? p.success : p['surface-outline-variant']),
            ),
          Column(
            children: [
              dot,
              SizedBox(height: space(1)),
              Text(_dayAndMonth(step.date),
                  softWrap: false,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, fontWeight: dateWeight, color: dateColor)),
              SizedBox(height: space(1)),
              Text(step.date.split('/').first,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 10, height: 12 / 10, color: p.onSurfaceVariantLow)),
            ],
          ),
        ],
      ),
    );

    if (widget.onSelect == null) return content;
    return GestureDetector(
      key: ValueKey('timeline-step-${step.number}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onSelect!(step.number),
      child: content,
    );
  }
}
