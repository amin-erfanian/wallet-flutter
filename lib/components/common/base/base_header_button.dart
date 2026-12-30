// Port of components/common/base/base-header-button.vue: the round button of
// page headers (settings, add, ...), 40px. [active] is for toggle buttons:
// the theme's primary while on; null for plain buttons.
// [dot]: a small primary dot on the corner (e.g. while filters are applied).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../glass_container.dart';
import 'base_icon.dart';

class BaseHeaderButton extends StatelessWidget {
  const BaseHeaderButton({
    super.key,
    required this.icon,
    this.label = '',
    this.active,
    this.onPressed,
    this.size = 40,
    this.hasShadow = true,
    this.dot = false,
    this.iconTurns,
  });

  final String icon;

  /// aria-label
  final String label;
  final bool? active;
  final VoidCallback? onPressed;

  /// `--header-button-size`
  final double size;

  /// false on pages where nothing has a shadow (the wallets page).
  final bool hasShadow;

  /// a small primary dot on the corner, e.g. while filters are applied
  final bool dot;

  /// spins the icon, e.g. while refreshing
  final Animation<double>? iconTurns;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isActive = active == true;
    return Semantics(
      button: true,
      label: label,
      toggled: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: GlassContainer(
          width: size,
          height: size,
          color: isActive ? p.primary : null,
          shadow: hasShadow && !isActive ? kHeaderGlassShadow : const [],
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              Center(
                child: RotationTransition(
                  turns: iconTurns ?? const AlwaysStoppedAnimation(0),
                  child: BaseIcon(icon, size: 20, color: isActive ? const Color(0xFFFAFAFA) : p.onSurface),
                ),
              ),
              // top right, ringed in the button's colour so it reads on any page
              if (dot)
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
    );
  }
}
