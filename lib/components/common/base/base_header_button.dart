// Port of components/common/base/base-header-button.vue (1.25): the round
// 40px button of page headers (back, settings, add, ...). [active] is for
// toggle buttons: green while on; null for plain buttons.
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
              color: active ? p.success : p.surfaceContainer,
              boxShadow: widget.hasShadow
                  ? const [BoxShadow(color: Color(0x0D000000), offset: Offset(0, 4), blurRadius: 20)]
                  : null,
            ),
            child: RotatedBox(
              quarterTurns: widget.iconQuarterTurns,
              child: BaseIcon(widget.icon, size: 20, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
