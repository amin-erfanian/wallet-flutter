import 'package:flutter/material.dart';

import 'palette_tokens.dart';

/// The `--palette-*` CSS variables as a ThemeExtension.
/// Use `context.palette.primary` or `context.palette['text-on-main-20']`.
@immutable
class PoolatoColors extends ThemeExtension<PoolatoColors> {
  const PoolatoColors(this.tokens, {required this.isDark, required this.toast});

  /// Same as `[data-theme='<mode>-<palette>']`: base theme merged with the palette.
  factory PoolatoColors.resolve({required bool isDark, required String palette}) {
    final mode = isDark ? 'dark' : 'light';
    final base = isDark ? darkThemeTokens : lightThemeTokens;
    final overrides =
        seasonalPalettes[palette]?[mode] ?? seasonalPalettes[defaultPalette]![mode]!;
    return PoolatoColors(
      {...base, ...overrides, 'bank': base['bank-icon-background']!},
      isDark: isDark,
      toast: isDark ? toastDark : toastLight,
    );
  }

  final Map<String, Color> tokens;
  final Map<String, Color> toast;
  final bool isDark;

  Color operator [](String name) => tokens[name] ?? const Color(0xFFFF00FF);

  /// `--icon-color-<name>`; 'bank' follows the theme like in CSS.
  Color icon(String? name) {
    if (name == 'bank') return tokens['bank-icon-background']!;
    return iconColors[name] ?? iconColors['honeydew']!;
  }

  /// `--note-priority-<name>` (high / medium / low / none).
  Color notePriority(String? name) =>
      (isDark ? notePriorityDark : notePriorityLight)[name] ??
      (isDark ? notePriorityDark : notePriorityLight)['none']!;

  Color get onSurface => this['on-surface'];
  Color get onSurfaceVariant => this['on-surface-variant'];
  Color get onSurfaceVariantLow => this['on-surface-variant-low'];
  Color get primary => this['primary'];
  Color get primaryShade => this['primary-shade'];
  Color get secondary => this['secondary'];
  Color get secondaryShade => this['secondary-shade'];
  Color get surface => this['surface'];
  Color get surfaceContainer => this['surface-container'];
  Color get surfaceContainerHigh => this['surface-container-high'];
  Color get surfaceContainerLow => this['surface-container-low'];
  Color get surfaceContainerLowest => this['surface-container-lowest'];
  Color get background => this['background'];
  Color get containerBackground => this['container-background'];
  Color get disabled => this['disabled'];
  Color get overlay => this['overlay'];
  Color get textOnMain10 => this['text-on-main-10'];
  Color get textOnMain20 => this['text-on-main-20'];
  Color get textOnMain30 => this['text-on-main-30'];
  Color get textOnMain40 => this['text-on-main-40'];
  Color get textOnMinor10 => this['text-on-minor-10'];
  Color get border10 => this['border-10'];
  Color get border20 => this['border-20'];
  Color get success => this['success'];
  Color get error => this['error'];
  Color get warning => this['warning'];

  @override
  PoolatoColors copyWith({Map<String, Color>? tokens, bool? isDark}) =>
      PoolatoColors(tokens ?? this.tokens, isDark: isDark ?? this.isDark, toast: toast);

  @override
  PoolatoColors lerp(PoolatoColors? other, double t) {
    if (other == null) return this;
    return PoolatoColors(
      {
        for (final key in tokens.keys)
          key: Color.lerp(tokens[key], other.tokens[key], t) ?? tokens[key]!,
      },
      isDark: t < 0.5 ? isDark : other.isDark,
      toast: t < 0.5 ? toast : other.toast,
    );
  }
}

extension PoolatoColorsContext on BuildContext {
  PoolatoColors get palette => Theme.of(this).extension<PoolatoColors>()!;
}
