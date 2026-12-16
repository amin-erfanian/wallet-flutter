// Port of components/shared/title-display.component.vue: the icon (on its
// colour; tap to pick another in the icon sheet), the name input, and a row
// of colour swatches. Its three v-models are value + on<Name> pairs.
import 'package:flutter/material.dart';

import '../../constants/icons.dart' as icon_sets;
import '../../constants/palette.dart' as palette_colors;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input.dart';
import 'icon_palette_bottom_sheet_component.dart';

class TitleDisplay extends StatelessWidget {
  const TitleDisplay({
    super.key,
    required this.name,
    required this.onName,
    this.icon = 'miscellaneous',
    this.onIcon,
    this.color = 'peacock',
    this.onColor,
    required this.dataLabel,
    this.isNameDisabled = false,
    this.isColorDisabled = false,
    this.iconSet,
    this.path = '',
    this.hasBackground = false,
  });

  final String name;
  final ValueChanged<String> onName;
  final String icon;
  final ValueChanged<String>? onIcon;
  final String color;
  final ValueChanged<String>? onColor;
  final String dataLabel;
  final bool isNameDisabled;
  final bool isColorDisabled;

  /// Defaults to the category icons.
  final List<String>? iconSet;
  final String path;
  final bool hasBackground;

  Future<void> _handleIconClick(BuildContext context) => showIconPaletteBottomSheet(
        context,
        title: 'انتخاب آیکون',
        mode: 'icon',
        icons: iconSet ?? [for (final i in icon_sets.categories) i],
        selectedIcon: icon,
        onIcon: onIcon,
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      color: hasBackground ? p.containerBackground : null,
      padding: EdgeInsets.symmetric(vertical: space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(8)),
            child: Row(
              children: [
                GestureDetector(
                  key: const ValueKey('title-display-icon'),
                  onTap: () => _handleIconClick(context),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(color)),
                    child: BaseIcon(icon, key: ValueKey(icon), path: path, size: 24, color: const Color(0xFFFAFAFA)),
                  ),
                ),
                SizedBox(width: space(4)),
                Expanded(
                  child: BaseTextInput(
                    key: const ValueKey('input-name'),
                    placeholder: dataLabel,
                    value: name,
                    enabled: !isNameDisabled,
                    onChanged: onName,
                    textStyle: PoolatoTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          if (!isColorDisabled) ...[
            SizedBox(height: space(4)),
            SizedBox(
              height: 42,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: space(4)),
                  itemCount: palette_colors.colors.length,
                  separatorBuilder: (_, _) => SizedBox(width: space(3)),
                  itemBuilder: (context, index) {
                    final colorName = palette_colors.colors.keys.elementAt(index);
                    return GestureDetector(
                      key: ValueKey('swatch-$colorName'),
                      onTap: () => onColor?.call(colorName),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(colorName)),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
