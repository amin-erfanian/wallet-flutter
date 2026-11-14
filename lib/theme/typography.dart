// Port of abstracts/_typography.scss (1rem = 16px).
// IranYekan ships 400/700/900; other weights resolve to the nearest one,
// exactly like the browser does with the same @font-face set.
import 'package:flutter/painting.dart';

const String kFontFamily = 'IranYekan';

TextStyle _t(double size, int weight, double lineHeightPx) => TextStyle(
      fontFamily: kFontFamily,
      fontSize: size,
      fontWeight: FontWeight.values[(weight ~/ 100) - 1],
      height: lineHeightPx / size,
      letterSpacing: 0,
    );

/// `@include typography(<name>)`
class PoolatoTypography {
  static final titleLarge = _t(32, 700, 32);
  static final titleMedium = _t(24, 400, 32);
  static final titleSmall = _t(14.4, 500, 20);
  static final labelLarge = _t(20, 700, 20);
  static final labelMedium = _t(18, 400, 20);
  static final labelSmall = _t(11.2, 500, 16);
  static final bodyLarge = _t(16, 500, 24);
  static final bodyMedium = _t(14, 500, 25.12);
  static final bodySmall = _t(12, 400, 16);
  static final caption = _t(12, 700, 19);
  static final button = _t(14, 500, 25);
  static final body1 = _t(16, 500, 26);
  static final body2 = _t(14, 800, 32);
  static final title = _t(16, 800, 32);
  static final title2 = _t(16, 600, 32);
  static final vTitleLarge = _t(20, 700, 28);
  static final vTitleMedium = _t(16, 700, 24);
  static final vTitleSmall = _t(14, 700, 20);
  static final vBodyLarge = _t(16, 400, 32);
  static final vBodyMedium = _t(14, 400, 28);
  static final vBodySmall = _t(12, 400, 20);
  static final vLabelLarge = _t(14, 700, 20);
  static final vLabelMedium = _t(12, 500, 16);
  static final vLabelSmall = _t(11, 400, 16);
}

/// abstracts/_shape.scss
class Radii {
  static const double r1x = 4, r2x = 8, r3x = 12, r4x = 16, r5x = 20, r6x = 24, r7x = 28, r8x = 32;
  static const double pill = 9999;
}

/// space(n) = 4px * n
double space(num n) => 4.0 * n;

/// $max-width
const double kMaxWidth = 480;
