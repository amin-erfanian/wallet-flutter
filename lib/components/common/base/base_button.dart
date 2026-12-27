// Port of components/common/base/base-button.vue
// variants: filled | tonal | outline | text; sizes: small | medium | large.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'base_icon.dart';

enum ButtonVariant { filled, tonal, outline, text }

enum ButtonSize { small, medium, large }

class BaseButton extends StatefulWidget {
  const BaseButton({
    super.key,
    this.child,
    this.onPressed,
    this.isLoading = false,
    this.loading,
    this.disabled = false,
    this.isBlock = false,
    this.icon,
    this.prependIcon,
    this.appendIcon,
    this.variant = ButtonVariant.filled,
    this.size = ButtonSize.large,
    this.backgroundColor,
  });

  /// Overrides the variant background (the Vue code did it with a CSS class).
  final Color? backgroundColor;

  final Widget? child;
  final VoidCallback? onPressed;
  final bool isLoading;

  /// The `#loading` slot: shown instead of the spinner while [isLoading].
  final Widget? loading;
  final bool disabled;
  final bool isBlock;

  /// Icon-only square button.
  final String? icon;
  final String? prependIcon;
  final String? appendIcon;
  final ButtonVariant variant;
  final ButtonSize size;

  @override
  State<BaseButton> createState() => _BaseButtonState();
}

class _BaseButtonState extends State<BaseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = widget;
    final isDisabled = w.isLoading || w.disabled;

    final height = switch (w.size) { ButtonSize.large => 48.0, ButtonSize.medium => 40.0, ButtonSize.small => 32.0 };
    final iconSize = w.size == ButtonSize.small ? 16.0 : 20.0;
    final radius = w.size == ButtonSize.small ? Radii.r2x : Radii.r3x;
    final textStyle = switch (w.size) {
      ButtonSize.large => const TextStyle(fontFamily: kFontFamily, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700),
      ButtonSize.medium => const TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500),
      ButtonSize.small => const TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, fontWeight: FontWeight.w400),
    };

    Color foreground = switch (w.variant) {
      ButtonVariant.filled => Colors.white,
      ButtonVariant.tonal => p['on-primary-container'],
      ButtonVariant.outline || ButtonVariant.text => p.primary,
    };
    Color background = switch (w.variant) {
      ButtonVariant.filled => p.primary,
      ButtonVariant.tonal => p['primary-container'],
      _ => Colors.transparent,
    };
    if (w.backgroundColor != null) background = w.backgroundColor!;
    Color border = w.variant == ButtonVariant.outline ? p.primary : Colors.transparent;
    if (w.disabled) {
      foreground = p['on-disabled'];
      if (w.variant == ButtonVariant.filled || w.variant == ButtonVariant.tonal) {
        background = p['disabled-container'];
      }
      if (w.variant == ButtonVariant.outline) border = p['disabled-container'];
    }

    Widget content;
    if (w.isLoading && w.loading != null) {
      content = w.loading!;
    } else if (w.isLoading) {
      content = SizedBox(
        width: iconSize,
        height: iconSize,
        child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
      );
    } else if (w.icon != null) {
      content = BaseIcon(w.icon!, size: iconSize, color: foreground);
    } else {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (w.prependIcon != null) ...[BaseIcon(w.prependIcon!, size: iconSize, color: foreground), SizedBox(width: space(2))],
          // Flexible: a long text wraps or is cut instead of running out
          if (w.child != null)
            Flexible(child: DefaultTextStyle.merge(style: textStyle.copyWith(color: foreground), child: w.child!)),
          if (w.appendIcon != null) ...[SizedBox(width: space(2)), BaseIcon(w.appendIcon!, size: iconSize, color: foreground)],
        ],
      );
    }

    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: isDisabled ? null : (_) => setState(() => _pressed = true),
      onTapUp: isDisabled ? null : (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: isDisabled ? null : w.onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeIn,
        height: height,
        width: w.icon != null ? height : (w.isBlock ? double.infinity : null),
        padding: EdgeInsets.symmetric(horizontal: w.icon != null ? 0 : (w.size == ButtonSize.small ? space(3) : space(4))),
        alignment: Alignment.center,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: _pressed ? p['pressed-layer'] : Colors.transparent,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: border),
        ),
        child: content,
      ),
    );
    return Semantics(button: true, enabled: !isDisabled, child: button);
  }
}
