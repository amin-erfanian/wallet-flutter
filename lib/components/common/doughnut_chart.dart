// The doughnut of the statistics, drawn like chart.js draws it in the client
// (cutout 80%, borderRadius 20, a 3px border in the card's colour): rounded
// slices with a gap between them. fl_chart can't round a slice's ends.
// The slices sweep in at first and slide to their new sizes on a change.
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

typedef DoughnutSlice = ({double value, Color color});

/// A drawn slice: clockwise angles from the top, in radians.
typedef _Arc = ({double start, double end, Color color});

class DoughnutChart extends StatefulWidget {
  const DoughnutChart({super.key, required this.slices, required this.borderColor, this.onSliceTap});

  final List<DoughnutSlice> slices;

  /// The card behind it: the gap between two slices.
  final Color borderColor;
  final ValueChanged<int>? onSliceTap;

  static const double _cutout = 0.8;
  static const double _borderWidth = 3;
  static const double _borderRadius = 20;

  static double outerRadiusOf(Size size) => math.max(0, (size.shortestSide - _borderWidth) / 2);

  @override
  State<DoughnutChart> createState() => _DoughnutChartState();
}

class _DoughnutChartState extends State<DoughnutChart> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  late final Animation<double> _progress = CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart);

  late List<_Arc> _to = _arcsOf(widget.slices);
  // every slice opens from the top
  late List<_Arc> _from = [for (final arc in _to) (start: 0, end: 0, color: arc.color)];

  static List<_Arc> _arcsOf(List<DoughnutSlice> slices) {
    final total = slices.fold<double>(0, (sum, slice) => sum + slice.value);
    var angle = 0.0;
    return [
      for (final slice in slices)
        (
          start: angle,
          end: angle += total > 0 ? slice.value / total * 2 * math.pi : 0,
          color: slice.color,
        ),
    ];
  }

  List<_Arc> get _current {
    final t = _progress.value;
    return [
      for (var i = 0; i < _to.length; i++)
        (
          start: lerpDouble(_from[i].start, _to[i].start, t)!,
          end: lerpDouble(_from[i].end, _to[i].end, t)!,
          color: Color.lerp(_from[i].color, _to[i].color, t)!,
        ),
    ];
  }

  static bool _isSame(List<_Arc> a, List<_Arc> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(DoughnutChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _arcsOf(widget.slices);
    if (_isSame(next, _to)) return;
    final current = _current;
    // a new slice opens at the end
    _from = [
      for (var i = 0; i < next.length; i++)
        i < current.length ? current[i] : (start: 2 * math.pi, end: 2 * math.pi, color: next[i].color),
    ];
    _to = next;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapUp(TapUpDetails details, Size size) {
    // room for a finger on both sides of the ring
    const slop = 10;
    final outer = DoughnutChart.outerRadiusOf(size);
    final offset = details.localPosition - size.center(Offset.zero);
    final distance = offset.distance;
    if (distance > outer + slop || distance < outer * DoughnutChart._cutout - slop) return;
    final angle = (math.atan2(offset.dy, offset.dx) + math.pi / 2) % (2 * math.pi);
    final index = _to.indexWhere((arc) => angle >= arc.start && angle < arc.end);
    if (index >= 0) widget.onSliceTap!(index);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        final size = constraints.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: widget.onSliceTap == null ? null : (details) => _onTapUp(details, size),
          child: AnimatedBuilder(
            animation: _progress,
            builder: (context, _) => CustomPaint(size: size, painter: _DoughnutPainter(_current, widget.borderColor)),
          ),
        );
      });
}

class _DoughnutPainter extends CustomPainter {
  const _DoughnutPainter(this.arcs, this.borderColor);

  final List<_Arc> arcs;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = DoughnutChart.outerRadiusOf(size);
    if (outer <= 0) return;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = DoughnutChart._borderWidth
      ..color = borderColor;
    canvas.translate(size.width / 2, size.height / 2);
    for (final arc in arcs) {
      if (arc.end - arc.start <= 0) continue;
      final path = _slicePath(outer, arc.start - math.pi / 2, arc.end - math.pi / 2);
      canvas.drawPath(path, Paint()..color = arc.color);
      canvas.drawPath(path, border);
    }
  }

  /// chart.js's pathArc.
  static Path _slicePath(double outer, double start, double end) {
    final inner = outer * DoughnutChart._cutout;
    final sweep = end - start;
    final half = (outer - inner) / 2;
    final corner = math.min(half, DoughnutChart._borderRadius);
    // a thin slice has no room for full corners
    final outerCorner = math.min(corner, (outer - corner) * sweep / 2);
    final innerCorner = math.min(corner, inner * sweep / 2);

    Offset at(double radius, double angle) => Offset(radius * math.cos(angle), radius * math.sin(angle));
    Rect around(Offset center, double radius) => Rect.fromCircle(center: center, radius: radius);

    final outerShift = outerCorner / (outer - outerCorner);
    final innerShift = innerCorner / (inner + innerCorner);
    final path = Path();
    void arc(Offset center, double radius, double from, double to) =>
        path.arcTo(around(center, radius), from, to - from, false);

    path.moveTo(at(outer, start + outerShift).dx, at(outer, start + outerShift).dy);
    // two halves: a full circle in one arcTo draws nothing
    final middle = (start + end) / 2;
    arc(Offset.zero, outer, start + outerShift, middle);
    arc(Offset.zero, outer, middle, end - outerShift);
    arc(at(outer - outerCorner, end - outerShift), outerCorner, end - outerShift, end + math.pi / 2);
    arc(at(inner + innerCorner, end - innerShift), innerCorner, end + math.pi / 2, end - innerShift + math.pi);
    arc(Offset.zero, inner, end - innerShift, middle);
    arc(Offset.zero, inner, middle, start + innerShift);
    arc(at(inner + innerCorner, start + innerShift), innerCorner, start + innerShift + math.pi, start + 1.5 * math.pi);
    arc(at(outer - outerCorner, start + outerShift), outerCorner, start - math.pi / 2, start + outerShift);
    return path..close();
  }

  @override
  bool shouldRepaint(_DoughnutPainter old) =>
      old.borderColor != borderColor || !_DoughnutChartState._isSame(old.arcs, arcs);
}
