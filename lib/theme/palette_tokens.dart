// Port of client/src/assets/scss/themes/_index.scss.
// Every key is the CSS custom property name without the `--palette-` prefix.
// CSS #RRGGBBAA is written as Color(0xAARRGGBB).
import 'package:flutter/painting.dart';

const Map<String, Color> lightThemeTokens = {
  'surface': Color(0xFFF7F7F7),
  'surface-container': Color(0xFFFFFFFF),
  'surface-container-high': Color(0xFFF2F2F2),
  'surface-container-low': Color(0xFFF7F7F7),
  'surface-container-lowest': Color(0xFFF5F5F5),
  'surface-outline-variant': Color(0xFFE5E5E5),
  'on-surface-variant': Color(0xFF666666),
  'on-surface-variant-low': Color(0xFF999999),
  'on-surface': Color(0xFF191919),
  'background': Color(0xFFEDF2F5),
  'skeleton-container': Color(0xFFE2E8F0),
  'container-background': Color(0xFFFAFAFA),
  'background-shadow': Color(0x80AEAEAE),
  'overlay': Color(0x50333333),
  'disabled': Color(0xFFB1AFB8),
  'primary-container': Color(0xFFEBFFEB),
  // tinted blocks, e.g. the add-transaction amount per transaction type
  'success-container': Color(0xFFDAFFEE),
  'on-success-container': Color(0xFF075107),
  'error-container': Color(0xFFFFDBDD),
  'info-container': Color(0xFFDDF2FF),
  'on-info-container': Color(0xFF00538A),
  'on-primary-container': Color(0xFF075107),
  'disabled-container': Color(0x1F191919),
  'on-disabled': Color(0x61191919),
  'pressed-layer': Color(0x0D000000),
  'text-on-main-10': Color(0xFF333333),
  'text-on-main-20': Color(0xFF444E5A),
  'text-on-main-30': Color(0xFF656565),
  'text-on-main-40': Color(0xFF7A7A7A),
  'text-on-minor-10': Color(0xFFFFFFFF),
  'text-on-minor-20': Color(0xFFEAEAEA),
  'text-on-minor-30': Color(0xFFCDCDCD),
  'text-on-minor-40': Color(0x157A7A7A),
  'border-10': Color(0xFFE5E5E5),
  'border-20': Color(0xFFBABABA),
  'icon': Color(0xFF737579),
  'input-placeholder': Color(0xFF999999),
  'input-icon': Color(0xFF191919),
  'input-text': Color(0xFF191919),
  'badge-background': Color(0xFFF7F7F7),
  'bank-icon-background': Color(0xFFFAFAFA),
  'toggle-track': Color(0xFFCCCCCC),
  'muted-button-background': Color(0xFF858585),
  'icon-muted': Color(0xFF999999),
  'success': Color(0xFF7FC97F),
  'success-shade': Color(0xFF6AB36B),
  'error': Color(0xFFF1414C),
  'error-shade': Color(0xFFFFEBEB),
  'warning': Color(0xFFF2AA01),
  'change-minus-color': Color(0xFFF1414C),
  'change-minus-bg': Color(0x50F1414C),
  'change-plus-color': Color(0xFF7FC97F),
  'change-plus-bg': Color(0x507FC97F),
};

const Map<String, Color> darkThemeTokens = {
  'surface': Color(0xFF22282A),
  'surface-container': Color(0xFF2B3132),
  'surface-container-high': Color(0xFF353C3D),
  'surface-container-low': Color(0xFF22282A),
  'surface-container-lowest': Color(0xFF1F2527),
  'surface-outline-variant': Color(0xFF5B5B5B),
  'on-surface-variant': Color(0xFFB0B0B0),
  'on-surface-variant-low': Color(0xFF8C8C8C),
  'on-surface': Color(0xFFEAEAEA),
  'background': Color(0xFF1A1F20),
  'skeleton-container': Color(0xFF555555),
  'container-background': Color(0xFF2B3132),
  'background-shadow': Color(0x4C484F50),
  'overlay': Color(0x80333333),
  'disabled': Color(0xFF5C5A62),
  'primary-container': Color(0xFF1F3A24),
  // tinted blocks, e.g. the add-transaction amount per transaction type
  'success-container': Color(0xFF003B1F),
  'on-success-container': Color(0xFFB8EFB8),
  'error-container': Color(0xFF550005),
  'info-container': Color(0xFF003152),
  'on-info-container': Color(0xFFA8D8FF),
  'on-primary-container': Color(0xFFB8EFB8),
  'disabled-container': Color(0x1FFFFFFF),
  'on-disabled': Color(0x61FFFFFF),
  'pressed-layer': Color(0x0DFFFFFF),
  'text-on-main-10': Color(0xFFFFFFFF),
  'text-on-main-20': Color(0xFFEAEAEA),
  'text-on-main-30': Color(0xFFB0B0B0),
  'text-on-main-40': Color(0xFF8C8C8C),
  'text-on-minor-10': Color(0xFF333333),
  'text-on-minor-20': Color(0xFF444E5A),
  'text-on-minor-30': Color(0xFF656565),
  'text-on-minor-40': Color(0x157A7A7A),
  'border-10': Color(0xFF5B5B5B),
  'border-20': Color(0xFF7A7A7A),
  'icon': Color(0xFF737579),
  'input-placeholder': Color(0xFF8C8C8C),
  'input-icon': Color(0xFFEAEAEA),
  'input-text': Color(0xFFEAEAEA),
  'badge-background': Color(0xFF2B3132),
  'bank-icon-background': Color(0xFFEAEAEA),
  'toggle-track': Color(0xFF4A5152),
  'muted-button-background': Color(0xFF4A5152),
  'icon-muted': Color(0xFF8C8C8C),
  'success': Color(0xFF5A9367),
  'success-shade': Color(0xFF4A7B57),
  'error': Color(0xFFC84848),
  'error-shade': Color(0xFF553D3D),
  'warning': Color(0xFFC59C00),
  'change-minus-color': Color(0xFFF1414C),
  'change-minus-bg': Color(0x30F1414C),
  'change-plus-color': Color(0xFF7FC97F),
  'change-plus-bg': Color(0x307FC97F),
};

/// $seasonal-palettes: palette -> mode -> overrides merged onto the base theme.
const Map<String, Map<String, Map<String, Color>>> seasonalPalettes = {
  'spring': {
    'light': {
      'primary': Color(0xFF7FC97F),
      'primary-shade': Color(0xFF6AB36B),
      'secondary': Color(0xFF4A90E2),
      'secondary-shade': Color(0xFF3B7CC6),
    },
    'dark': {
      'primary': Color(0xFF5A9367),
      'primary-shade': Color(0xFF4A7B57),
      'secondary': Color(0xFF7FB3F0),
      'secondary-shade': Color(0xFF6596CC),
    },
  },
  'coral': {
    'light': {
      'primary': Color(0xFFF08072),
      'primary-shade': Color(0xFFDA6C5F),
      'secondary': Color(0xFFA63D2E),
      'secondary-shade': Color(0xFF872F23),
    },
    'dark': {
      'primary': Color(0xFFC45A4C),
      'primary-shade': Color(0xFFA54A3E),
      'secondary': Color(0xFFE78F7E),
      'secondary-shade': Color(0xFFC27062),
    },
  },
  'ocean': {
    'light': {
      'primary': Color(0xFF4A90E2),
      'primary-shade': Color(0xFF3B7CC6),
      'secondary': Color(0xFF2B4F85),
      'secondary-shade': Color(0xFF223E69),
    },
    'dark': {
      'primary': Color(0xFF2C6CBF),
      'primary-shade': Color(0xFF22579B),
      'secondary': Color(0xFF5899E6),
      'secondary-shade': Color(0xFF4577B8),
    },
  },
  'lavender': {
    'light': {
      'primary': Color(0xFFA978D4),
      'primary-shade': Color(0xFF8F61B5),
      'secondary': Color(0xFF69458F),
      'secondary-shade': Color(0xFF523671),
    },
    'dark': {
      'primary': Color(0xFF7A56A3),
      'primary-shade': Color(0xFF654586),
      'secondary': Color(0xFFA689D8),
      'secondary-shade': Color(0xFF8369AA),
    },
  },
  'sunset': {
    'light': {
      'primary': Color(0xFFFF8A5C),
      'primary-shade': Color(0xFFE6714A),
      'secondary': Color(0xFF993E20),
      'secondary-shade': Color(0xFF732F18),
    },
    'dark': {
      'primary': Color(0xFFC15530),
      'primary-shade': Color(0xFF9D4326),
      'secondary': Color(0xFFE68F70),
      'secondary-shade': Color(0xFFB87259),
    },
  },
  'berry': {
    'light': {
      'primary': Color(0xFFEC5A87),
      'primary-shade': Color(0xFFD44670),
      'secondary': Color(0xFF6B2038),
      'secondary-shade': Color(0xFF50182A),
    },
    'dark': {
      'primary': Color(0xFFA23C64),
      'primary-shade': Color(0xFF852F51),
      'secondary': Color(0xFFC7769B),
      'secondary-shade': Color(0xFF9F5D7C),
    },
  },
};

const String defaultPalette = 'spring';
const List<String> paletteNames = [
  'spring',
  'coral',
  'ocean',
  'lavender',
  'sunset',
  'berry',
];

/// abstracts/_colors.scss $icon (item colors chosen in the color picker).
const Map<String, Color> iconColors = {
  'tomato': Color(0xFFE24040),
  'coral': Color(0xFFFF6F61),
  'tangerine': Color(0xFFFF8A65),
  'pink': Color(0xFFFFB300),
  'banana': Color(0xFFFFD54F),
  'yellow': Color(0xFFFFF176),
  'sea-green': Color(0xFFA5D6A7),
  'mint': Color(0xFF9CCC65),
  'peacock': Color(0xFF66BB6A),
  'teal': Color(0xFF00897B),
  'basil': Color(0xFF4DB6AC),
  'pale-blue': Color(0xFF80DEEA),
  'sky-blue': Color(0xFF29B6F6),
  'powder-blue': Color(0xFF1E88E5),
  'denim': Color(0xFF5C6BC0),
  'purple': Color(0xFF7986CB),
  'steel-blue': Color(0xFF9575CD),
  'lavender': Color(0xFFCE93D8),
  'mauve': Color(0xFFBA68C8),
  'hot-pink': Color(0xFFEC407A),
  'flamingo': Color(0xFFF06292),
  'light-pink': Color(0xFFF48FB1),
  'pale-turquoise': Color(0xFFA1887F),
  'mocha': Color(0xFF795548),
  'espresso': Color(0xFF4E342E),
  'honeydew': Color(0xFF9E9E9E),
};

/// $note-priority-light / $note-priority-dark (`--note-priority-<name>`): notes' priority
/// (constants/note.js), kept apart from the status colors.
const Map<String, Color> notePriorityLight = {
  'high': Color(0xFFE5484D),
  'medium': Color(0xFFF0A020),
  'low': Color(0xFF3B82F6),
  'none': Color(0xFF9E9E9E),
};
const Map<String, Color> notePriorityDark = {
  'high': Color(0xFFF2666A),
  'medium': Color(0xFFF5B84A),
  'low': Color(0xFF6AA5FF),
  'none': Color(0xFF7A7A7A),
};

/// $toast-light / $toast-dark
/// $check-badge-light / $check-badge-dark (`--check-badge-<name>`): checks' status and type badges
const Map<String, Color> checkBadgeLight = {
  'in_progress-bg': Color(0xFFE3EEFC),
  'in_progress-fg': Color(0xFF1A5BAD),
  'deposited-bg': Color(0xFFFFF1D6),
  'deposited-fg': Color(0xFF8A5A00),
  'collected-bg': Color(0xFFE6F4E6),
  'collected-fg': Color(0xFF2F7A33),
  'entrusted-bg': Color(0xFFEEE7F8),
  'entrusted-fg': Color(0xFF6A3FB5),
  'returned-bg': Color(0xFFEEEEEE),
  'returned-fg': Color(0xFF616161),
  'bounced-bg': Color(0xFFFFDBDD),
  'bounced-fg': Color(0xFFB3261E),
  'expense-bg': Color(0xFFFDECEC),
  'expense-fg': Color(0xFFC62828),
  'income-bg': Color(0xFFE6F4E6),
  'income-fg': Color(0xFF2F7A33),
};

const Map<String, Color> checkBadgeDark = {
  'in_progress-bg': Color(0xFF1C2C44),
  'in_progress-fg': Color(0xFF8FB8F2),
  'deposited-bg': Color(0xFF3A2C0E),
  'deposited-fg': Color(0xFFF0C46A),
  'collected-bg': Color(0xFF1F3A24),
  'collected-fg': Color(0xFF8FD48F),
  'entrusted-bg': Color(0xFF2E2443),
  'entrusted-fg': Color(0xFFC3A6F0),
  'returned-bg': Color(0xFF353C3D),
  'returned-fg': Color(0xFFC2C2C2),
  'bounced-bg': Color(0xFF550005),
  'bounced-fg': Color(0xFFFFB4B0),
  'expense-bg': Color(0xFF4A1515),
  'expense-fg': Color(0xFFFF8A80),
  'income-bg': Color(0xFF1F3A24),
  'income-fg': Color(0xFF8FD48F),
};

const Map<String, Color> toastLight = {
  'info': Color(0xFF53C5D5),
  'success': Color(0xFF7FC97F),
  'warning': Color(0xFFF2AA01),
  'error': Color(0xFFF1414C),
};
const Map<String, Color> toastDark = {
  'info': Color(0xFF00819B),
  'success': Color(0xFF5A9367),
  'warning': Color(0xFFC59C00),
  'error': Color(0xFFC84848),
};
