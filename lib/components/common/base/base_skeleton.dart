// Port of components/common/base/base-skeleton.vue (shimmer 1.5s).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';

class BaseSkeleton extends StatefulWidget {
  const BaseSkeleton({super.key, this.width = 100, this.height = 16, this.radius = 8, this.fullWidth = false});
  final double width;
  final double height;
  final double radius;
  final bool fullWidth;

  @override
  State<BaseSkeleton> createState() => _BaseSkeletonState();
}

class _BaseSkeletonState extends State<BaseSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        width: widget.fullWidth ? double.infinity : widget.width,
        height: widget.height,
        child: ColoredBox(
          color: p['skeleton-container'],
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => FractionalTranslation(
              translation: Offset(-1 + 2 * _c.value, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Colors.transparent, p.containerBackground, Colors.transparent]),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
