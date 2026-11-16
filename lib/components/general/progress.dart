// Port of components/general/progress.vue, `type="bar"` only for now (the
// `pie` type is ported with its first user, the budget views).
// Track: --palette-background, 8px, radius 4; fill #7fc97f (or, with
// colorChange, orange > 70% and red > 90%); width animates 0.3s ease.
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
