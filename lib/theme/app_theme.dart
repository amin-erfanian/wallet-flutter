import 'package:flutter/material.dart';

import 'poolato_colors.dart';
import 'typography.dart';

/// Builds the ThemeData for `<mode>-<palette>` (the old `data-theme` attribute).
ThemeData buildPoolatoTheme({required bool isDark, required String palette}) {
  final colors = PoolatoColors.resolve(isDark: isDark, palette: palette);
  final scheme = ColorScheme.fromSeed(
    seedColor: colors.primary,
    brightness: isDark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: colors.primary,
    secondary: colors.secondary,
    surface: colors.surface,
    error: colors.error,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    scaffoldBackgroundColor: colors.surface,
    textTheme: ThemeData(brightness: scheme.brightness)
        .textTheme
        .apply(
          fontFamily: kFontFamily,
          bodyColor: colors.textOnMain20,
          displayColor: colors.textOnMain20,
        ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    extensions: [colors],
  );
}
