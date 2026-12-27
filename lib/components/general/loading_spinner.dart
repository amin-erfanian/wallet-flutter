// Port of components/general/loading-spinner.vue, its default 'three-bounce'
// kind: three dots growing and shrinking in turn (1.4s), faded in over 2s so
// a quick load shows nothing.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';

class LoadingSpinner extends StatefulWidget {
  const LoadingSpinner({super.key});

  @override
  State<LoadingSpinner> createState() => _LoadingSpinnerState();
}

class _LoadingSpinnerState extends State<LoadingSpinner> with SingleTickerProviderStateMixin {
  static const _period = 1.4;
  late final AnimationController _bounce =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  // 0%, 80%, 100%: scale(0); 40%: scale(1), each step ease-in-out
  double _scale(double t) {
    if (t < 0.4) return Curves.easeInOut.transform(t / 0.4);
    if (t < 0.8) return 1 - Curves.easeInOut.transform((t - 0.4) / 0.4);
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(seconds: 2),
      builder: (context, t, child) => Opacity(opacity: t < 0.5 ? 0 : (t - 0.5) * 2, child: child),
      child: AnimatedBuilder(
        animation: _bounce,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final delay in const [0.32, 0.16, 0.0])
              Transform.scale(
                scale: _scale((_bounce.value + delay / _period) % 1),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: context.palette.primary, shape: BoxShape.circle),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
