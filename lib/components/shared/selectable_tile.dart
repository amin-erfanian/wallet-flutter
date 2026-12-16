// The bordered row the selection sheets share (resource-, commission-type-
// and category-bottom-sheet): outline-variant border, radius 12; selected it
// turns primary-container with a primary border (0.2s ease).
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

class SelectableTile extends StatelessWidget {
  const SelectableTile({
    super.key,
    required this.selected,
    required this.child,
    this.onTap,
    this.padding,
    this.radius = Radii.r3x,
  });

  final bool selected;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: const Cubic(0.25, 0.1, 0.25, 1.0),
        padding: padding ?? EdgeInsets.all(space(3)),
        decoration: BoxDecoration(
          color: selected ? p['primary-container'] : Colors.transparent,
          border: Border.all(color: selected ? p.primary : p['surface-outline-variant']),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      ),
    );
  }
}

/// The 20px primary circle with a tick marking the picked row.
class SelectedCheck extends StatelessWidget {
  const SelectedCheck({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: context.palette.primary),
      child: const BaseIcon('tick', size: 16, color: Color(0xFFFAFAFA)),
    );
  }
}

/// A sheet's v-title-medium heading.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: PoolatoTypography.vTitleMedium.copyWith(color: context.palette.onSurface));
}
