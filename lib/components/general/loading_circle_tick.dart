// Port of components/general/loading-circle-tick.vue: a 50px spinning arc
// (dasharray 20, 150 on an r=20 circle); when [isLoadingComplete] turns on,
// the arc grows to a full circle over 700ms and a tick draws itself (500ms,
// after 200ms).
import 'dart:math' as math;

import 'package:flutter/material.dart';

class LoadingCircleTick extends StatefulWidget {
  const LoadingCircleTick({
    super.key,
    this.isLoadingComplete = false,
    this.color = const Color(0xFFFAFAFA),
    this.size = 50,
  });

  final bool isLoadingComplete;
  final Color color;
  final double size;

  @override
  State<LoadingCircleTick> createState() => _LoadingCircleTickState();
}

class _LoadingCircleTickState extends State<LoadingCircleTick> with TickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  late final AnimationController _fill =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final AnimationController _tick =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    if (widget.isLoadingComplete) _complete();
  }

  @override
  void didUpdateWidget(LoadingCircleTick old) {
    super.didUpdateWidget(old);
    if (widget.isLoadingComplete && !old.isLoadingComplete) _complete();
    if (!widget.isLoadingComplete && old.isLoadingComplete) {
      _fill.reset();
      _tick.reset();
    }
  }

  void _complete() {
    _fill.forward(from: 0);
    _tick.forward(from: 0);
  }

  @override
  void dispose() {
    _spin.dispose();
    _fill.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_spin, _fill, _tick]),
        builder: (context, _) => CustomPaint(
          painter: _CircleTickPainter(
            rotation: _spin.value,
            dash: 20 + _fill.value * 105,
            // the tick starts 200ms in and takes 500ms (ease-in-out)
            tick: widget.isLoadingComplete
                ? Curves.easeInOut.transform(((_tick.value * 700 - 200) / 500).clamp(0.0, 1.0))
                : 0,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

class _CircleTickPainter extends CustomPainter {
  _CircleTickPainter({required this.rotation, required this.dash, required this.tick, required this.color});

  final double rotation;
  final double dash; // stroke-dasharray length on the r=20 circle
  final double tick; // 0..1
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 50;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * scale
      ..strokeCap = StrokeCap.round;

    const circumference = 2 * math.pi * 20;
    final sweep = (math.min(dash, circumference) / circumference) * 2 * math.pi;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(rotation * 2 * math.pi);
    // SVG circles start at 3 o'clock
    canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: 20 * scale), 0, sweep, false, paint);
    canvas.restore();

    if (tick > 0) {
      // the CSS tick: a 6x14 corner rotated into a check mark, centred
      final cx = size.width / 2 - 2 * scale;
      final cy = size.height / 2 + 2 * scale;
      final short = Offset(cx - 5 * scale, cy - 1 * scale);
      final corner = Offset(cx - 1 * scale, cy + 3 * scale);
      final long = Offset(cx + 7 * scale, cy - 6 * scale);
      final path = Path()..moveTo(short.dx, short.dy);
      // first 40%: the short leg, then the long one
      if (tick < 0.4) {
        final t = tick / 0.4;
        path.lineTo(short.dx + (corner.dx - short.dx) * t, short.dy + (corner.dy - short.dy) * t);
      } else {
        final t = (tick - 0.4) / 0.6;
        path
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx + (long.dx - corner.dx) * t, corner.dy + (long.dy - corner.dy) * t);
      }
      canvas.drawPath(path, paint..strokeCap = StrokeCap.square);
    }
  }

  @override
  bool shouldRepaint(_CircleTickPainter old) =>
      old.rotation != rotation || old.dash != dash || old.tick != tick || old.color != color;
}
