// Port of views/tools/goals/goal-progress-ring.vue: a 90px ring with a 9px
// stroke, filled clockwise from the top in the goal's colour (round caps;
// nothing at 0%), with the percent and "پیشرفت" in the middle.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class GoalProgressRing extends StatelessWidget {
  const GoalProgressRing({super.key, this.progress = 0, this.color});

  /// 0-100
  final int progress;

  /// --goal-color, else the primary colour
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      value: '$progress%',
      child: SizedBox(
        width: 90,
        height: 90,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                // stroke-dasharray transition 0.4s ease
                tween: Tween(end: progress.clamp(0, 100) / 100),
                duration: const Duration(milliseconds: 400),
                curve: Curves.ease,
                builder: (context, fraction, _) => CustomPaint(
                  painter: _RingPainter(
                    fraction: fraction,
                    showFill: progress > 0,
                    track: p['surface-outline-variant'],
                    fill: color ?? p.primary,
                  ),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$progress%', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                Text('پیشرفت', style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.showFill, required this.track, required this.fill});

  final double fraction;
  final bool showFill;
  final Color track;
  final Color fill;

  static const double _stroke = 9;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 90;
    final radius = (45 - _stroke / 2) * scale;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke * scale
      ..color = track;
    canvas.drawCircle(center, radius, paint);
    // at 0% the round caps would still draw a dot
    if (!showFill || fraction <= 0) return;
    paint
      ..color = fill
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, 2 * math.pi * fraction, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.showFill != showFill || old.track != track || old.fill != fill;
}
