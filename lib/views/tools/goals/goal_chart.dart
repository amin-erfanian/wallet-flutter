// Port of views/tools/goals/goal-chart.vue: what a goal held on each day with
// a transaction, and today (GoalSavings.goalTimeline), with its target as a dashed line.
// Tapping or sliding over it shows a day's amount and the share of each
// source; a tap elsewhere hides it. Time goes left to right, as on the other
// charts.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../composables/use_goal_savings.dart' show GoalTimelineDay;
import '../../../stores/goal/goal_state.dart' show goalDateComparable;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/goal_utilities.dart';

const double _height = 170;
// room for the flag, or the selected dot, over the highest point
const double _paddingTop = 26;
const double _paddingX = 8;
const double _baseline = _height - 8;
const double _flagSize = 16;
// with more points than this the dots would cover the line
const int _maxDots = 30;
const int _maxShares = 4;
const double _tooltipMaxWidth = 190;
const double _tooltipGap = 12;

class GoalChart extends StatefulWidget {
  const GoalChart({
    super.key,
    required this.points,
    required this.target,
    required this.color,
    required this.currency,
    required this.formatAmount,
  });

  /// at least one
  final List<GoalTimelineDay> points;
  final num target;
  final Color color;

  /// the unit [formatAmount] shows amounts in
  final String currency;
  final String Function(num amount) formatAmount;

  @override
  State<GoalChart> createState() => _GoalChartState();
}

class _GoalChartState extends State<GoalChart> {
  int? _selected;

  @override
  void didUpdateWidget(GoalChart old) {
    super.didUpdateWidget(old);
    // another day may be at the same place now
    if (old.points.length != widget.points.length ||
        old.points.first.date != widget.points.first.date ||
        old.points.last.date != widget.points.last.date) {
      _selected = null;
    }
  }

  // spaced by real time, so a long gap looks like one
  List<Offset> _places(double width) {
    final highest = widget.points.fold<num>(widget.target, (max, point) => math.max(max, point.total));
    final times = [for (final point in widget.points) goalDateComparable(point.date) ?? 0];
    final span = times.last - times.first;
    return [
      for (var i = 0; i < times.length; i++)
        Offset(
          // a day alone is a point in the middle
          span == 0 ? width / 2 : _paddingX + (times[i] - times.first) / span * (width - 2 * _paddingX),
          _yOf(widget.points[i].total, highest),
        ),
    ];
  }

  double _yOf(num value, num highest) => _baseline - (highest > 0 ? value / highest : 0) * (_baseline - _paddingTop);

  void _selectNearest(double x, List<Offset> places) {
    var nearest = 0;
    for (var i = 1; i < places.length; i++) {
      if ((places[i].dx - x).abs() < (places[nearest].dx - x).abs()) nearest = i;
    }
    if (nearest != _selected) setState(() => _selected = nearest);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dateStyle = PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow);
    return Semantics(
      label: 'نمودار روند پس‌انداز',
      child: TapRegion(
        onTapOutside: (_) {
          if (_selected != null) setState(() => _selected = null);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // a set height: the page asks for intrinsic sizes, which a
            // LayoutBuilder can't give
            SizedBox(
              height: _height,
              child: LayoutBuilder(builder: (context, constraints) => _chart(p, constraints.maxWidth)),
            ),
            SizedBox(height: space(1)),
            Row(
              textDirection: TextDirection.ltr,
              mainAxisAlignment:
                  widget.points.length == 1 ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
              children: [
                Text(formatGoalDate(widget.points.first.date), style: dateStyle),
                if (widget.points.length > 1) Text(formatGoalDate(widget.points.last.date), style: dateStyle),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart(PoolatoColors p, double width) {
    final places = _places(width);
    final highest = widget.points.fold<num>(widget.target, (max, point) => math.max(max, point.total));
    final reached = widget.points.indexWhere((point) => point.isReached);
    final selected = _selected;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('goal-chart'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _selectNearest(details.localPosition.dx, places),
            // sideways only: up and down scrolls the page
            onHorizontalDragStart: (details) => _selectNearest(details.localPosition.dx, places),
            onHorizontalDragUpdate: (details) => _selectNearest(details.localPosition.dx, places),
            child: CustomPaint(
              painter: _ChartPainter(
                places: places,
                targetY: _yOf(widget.target, highest),
                selected: selected,
                color: widget.color,
                muted: p.onSurfaceVariantLow,
                cursor: p['surface-outline-variant'],
                background: p.surfaceContainer,
              ),
            ),
          ),
        ),
        if (reached >= 0)
          Positioned(
            left: places[reached].dx - _flagSize,
            top: places[reached].dy - _flagSize - 6,
            child: IgnorePointer(child: BaseIcon('flag', size: _flagSize, color: widget.color)),
          ),
        if (selected != null) _tooltip(p, widget.points[selected], places[selected].dx, width),
      ],
    );
  }

  // beside the point, on the side with more room
  Widget _tooltip(PoolatoColors p, GoalTimelineDay day, double x, double chartWidth) {
    final width = math.min(_tooltipMaxWidth, chartWidth);
    final left = x > chartWidth / 2 ? x - _tooltipGap - width : x + _tooltipGap;
    final small = PoolatoTypography.vLabelSmall.copyWith(color: p.onSurface);
    final muted = small.copyWith(color: p.onSurfaceVariantLow);
    final hidden = day.shares.length - _maxShares;
    return Positioned(
      left: left.clamp(0, chartWidth - width).toDouble(),
      top: 0,
      width: width,
      child: IgnorePointer(
        child: Container(
          key: const ValueKey('goal-chart-tooltip'),
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(2.5)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            border: Border.all(color: p['surface-outline-variant']),
            borderRadius: BorderRadius.circular(Radii.r2x),
            boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 20, offset: Offset(0, 4))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${formatGoalDate(day.date)}${day.isReached ? ' · رسیدن به هدف' : ''}', style: muted),
              SizedBox(height: space(1)),
              Text('${widget.formatAmount(day.total)} ${widget.currency}',
                  style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
              for (final share in day.shares.take(_maxShares)) ...[
                SizedBox(height: space(1)),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(share.color)),
                    ),
                    SizedBox(width: space(1)),
                    Expanded(
                      child: Text(share.name, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: small),
                    ),
                    SizedBox(width: space(1)),
                    Text(widget.formatAmount(share.value), softWrap: false, style: small),
                    SizedBox(width: space(1)),
                    Text('${share.percent}%', softWrap: false, style: muted),
                  ],
                ),
              ],
              if (hidden > 0) ...[
                SizedBox(height: space(1)),
                Text('و $hidden منبع دیگر', style: muted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.places,
    required this.targetY,
    required this.selected,
    required this.color,
    required this.muted,
    required this.cursor,
    required this.background,
  });

  final List<Offset> places;
  final double targetY;
  final int? selected;
  final Color color;
  final Color muted;
  final Color cursor;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Path()..addPolygon(places, false);
    final area = Path()
      ..addPolygon([...places, Offset(places.last.dx, _baseline), Offset(places.first.dx, _baseline)], true);
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.1));

    final dashed = Paint()
      ..color = muted
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, targetY), Offset(math.min(x + 4, size.width), targetY), dashed);
    }
    final label = TextPainter(
      text: TextSpan(text: 'هدف', style: TextStyle(fontFamily: kFontFamily, fontSize: 11, color: muted)),
      textDirection: TextDirection.rtl,
    )..layout();
    label.paint(canvas, Offset(0, targetY - label.height - 2));
    label.dispose();

    final current = selected;
    if (current != null) {
      canvas.drawLine(
        Offset(places[current].dx, _paddingTop),
        Offset(places[current].dx, _baseline),
        Paint()
          ..color = cursor
          ..strokeWidth = 1,
      );
    }

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < places.length; i++) {
      if (places.length > _maxDots && i != current) continue;
      final radius = i == current ? 6.0 : 4.0;
      canvas.drawCircle(places[i], radius + 1, Paint()..color = background);
      canvas.drawCircle(places[i], radius - 1, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}
