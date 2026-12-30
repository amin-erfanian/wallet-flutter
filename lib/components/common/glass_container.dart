// Port of components/common/glass-container.vue: a solid surface with a soft
// shadow, for the header buttons and the footer. It grows while it's pressed.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';

/// `--glass-shadow` of the header buttons.
const List<BoxShadow> kHeaderGlassShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 2), blurRadius: 14),
];

class GlassContainer extends StatefulWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.active = false,
    this.color,
    this.shadow = const [],
    this.borderRadius = const BorderRadius.all(Radius.circular(9999)),
    this.width,
    this.height,
    this.padding,
  });

  final Widget child;

  /// Keeps the pressed look, e.g. while something inside is dragged.
  final bool active;

  /// `--glass-background`, surface-container by default.
  final Color? color;
  final List<BoxShadow> shadow;
  final BorderRadius borderRadius;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;

  @override
  State<GlassContainer> createState() => _GlassContainerState();
}

class _GlassContainerState extends State<GlassContainer> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: AnimatedScale(
          scale: _pressed || widget.active ? 1.05 : 1,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: widget.width,
            height: widget.height,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: widget.color ?? context.palette.surfaceContainer,
              borderRadius: widget.borderRadius,
              boxShadow: widget.shadow,
            ),
            child: widget.child,
          ),
        ),
      );
}
