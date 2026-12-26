// Port of components/general/progress.vue: `type="bar"` ([ProgressBar]) and
// `type="pie"` ([ProgressPie]).
// Track: --palette-background, 8px, radius 4; fill #7fc97f (or, with
// colorChange, orange > 70% and red > 90%); width animates 0.3s ease.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';

class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.percentage,
    this.barHeight = 8,
    this.colorChange = false,
  });

  final double percentage;
  final double barHeight;
  final bool colorChange;

  Color get progressColor {
    if (!colorChange) return const Color(0xFF7FC97F);
    if (percentage > 90) return const Color(0xFFFF4D4D);
    if (percentage > 70) return const Color(0xFFFFA64D);
    return const Color(0xFF7FC97F);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: barHeight,
        width: double.infinity,
        color: context.palette.background,
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 300),
          curve: Curves.ease,
          widthFactor: (percentage / 100).clamp(0.0, 1.0),
          heightFactor: 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            color: progressColor,
          ),
        ),
      ),
    );
  }
}

/// `type="pie"`: a green slice from the top, clockwise, over a faint disc
/// (#77777710); full at 100%.
class ProgressPie extends StatelessWidget {
  const ProgressPie({super.key, required this.percentage, this.size = 120});

  final double percentage;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _PiePainter(percentage)));
}

class _PiePainter extends CustomPainter {
  const _PiePainter(this.percentage);
  final double percentage;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(rect, Paint()..color = const Color(0x10777777));
    const green = Color(0xFF7FC97F);
    if (percentage >= 100) {
      canvas.drawOval(rect, Paint()..color = green);
    } else if (percentage > 0) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * percentage / 100, true, Paint()..color = green);
    }
  }

  @override
  bool shouldRepaint(_PiePainter old) => old.percentage != percentage;
}
