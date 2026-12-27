// Port of components/common/base/base-header-button.vue (1.25): the round
// 40px button of page headers (back, settings, add, ...). [active] is for
// toggle buttons: the theme's primary while on; null for plain buttons.
// [dot]: a small primary dot on the corner (e.g. while filters are applied).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import 'base_icon.dart';

class BaseHeaderButton extends StatefulWidget {
  const BaseHeaderButton({
    super.key,
    required this.icon,
    this.label = '',
    this.active,
    this.onPressed,
    this.iconQuarterTurns = 0,
    this.hasShadow = true,
    this.dot = false,
    this.iconTurns,
  });

  final String icon;

  /// aria-label
  final String label;
  final bool? active;
  final VoidCallback? onPressed;

  /// Rotates the icon (the return header's vertical direction).
  final int iconQuarterTurns;

  /// false on pages where nothing has a shadow (the wallets page).
  final bool hasShadow;

  /// a small primary dot on the corner, e.g. while filters are applied
  final bool dot;

  /// spins the icon, e.g. while refreshing
  final Animation<double>? iconTurns;

  @override
  State<BaseHeaderButton> createState() => _BaseHeaderButtonState();
}

class _BaseHeaderButtonState extends State<BaseHeaderButton> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = widget.active == true;
    final color = active ? const Color(0xFFFAFAFA) : p.onSurface;
    return Semantics(
      button: true,
      label: widget.label,
      toggled: widget.active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1,
          duration: const Duration(milliseconds: 150),
          curve: Curves.ease,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.ease,
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? p.primary : p.surfaceContainer,
              boxShadow: widget.hasShadow
                  ? const [BoxShadow(color: Color(0x0D000000), offset: Offset(0, 4), blurRadius: 20)]
                  : null,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                Center(
                  child: RotatedBox(
                    quarterTurns: widget.iconQuarterTurns,
                    child: RotationTransition(
                      turns: widget.iconTurns ?? const AlwaysStoppedAnimation(0),
                      child: BaseIcon(widget.icon, size: 20, color: color),
                    ),
                  ),
                ),
                // top right, ringed in the button's colour so it reads on any page
                if (widget.dot)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: IgnorePointer(
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.primary,
                          border: Border.all(color: p.surfaceContainer, width: 2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
