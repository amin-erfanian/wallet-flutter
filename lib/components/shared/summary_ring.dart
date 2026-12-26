// The ring of the summary cards (loans, budget page): a share around a ring
// from its top, clockwise (CSS conic-gradient(color 0 p, track p 100%)),
// with a hole in the card's colour and the percent (and a label) in it.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class SummaryRing extends StatelessWidget {
  const SummaryRing({
    super.key,
    required this.percent,
    required this.color,
    required this.holeColor,
    this.label,
    this.percentFontSize = 16,
    this.semanticsLabel,
  });

  /// 0..100 (more is drawn full)
  final num percent;
  final Color color;

  /// the card's background, seen through the ring's hole
  final Color holeColor;
  final String? label;
  final double percentFontSize;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = percent.clamp(0, 100) / 100;
    return Semantics(
      image: true,
      label: semanticsLabel,
      child: SizedBox(
        width: 72,
        height: 72,
        child: CustomPaint(
          painter: _RingPainter(fraction: shown.toDouble(), color: color, track: p.surfaceContainer),
          child: Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(shape: BoxShape.circle, color: holeColor),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${percent.round()}٪',
                    style: TextStyle(
                      fontFamily: kFontFamily,
                      fontSize: percentFontSize,
                      fontWeight: FontWeight.w700,
                      height: 20 / percentFontSize,
                      color: p.onSurface,
                    ),
                  ),
                  if (label != null)
                    Text(label!,
                        style: TextStyle(
                            fontFamily: kFontFamily, fontSize: 10, height: 14 / 10, color: p['on-primary-container'])),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.fraction, required this.color, required this.track});
  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(rect, Paint()..color = track);
    if (fraction > 0) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, true, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color || old.track != track;
}
