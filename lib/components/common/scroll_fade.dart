// Port of the scroll-fade mixin (scss/abstracts/_mixin.scss): the background
// of a header or footer that content scrolls behind. The page's colour,
// see-through, fading out slowly at its inner edge.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

class ScrollFade extends StatelessWidget {
  const ScrollFade({super.key, required this.color, this.toTop = false, this.child});

  final Color color;

  /// The inner edge is the top one (a footer), not the bottom one (a header).
  final bool toTop;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ScrollFadePainter(color, toTop), child: child);
}

class _ScrollFadePainter extends CustomPainter {
  const _ScrollFadePainter(this.color, this.toTop);

  final Color color;
  final bool toTop;

  static const double _fadeLength = 48;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: toTop ? Alignment.bottomCenter : Alignment.topCenter,
          end: toTop ? Alignment.topCenter : Alignment.bottomCenter,
          colors: [color, color.withValues(alpha: color.a * 0.6), color.withValues(alpha: 0)],
          stops: [0, math.max(0, 1 - _fadeLength / size.height), 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ScrollFadePainter old) => old.color != color || old.toTop != toTop;
}
