// Port of components/shared/icon-palette-bottom-sheet.component.vue.
// The icon and background-colour pickers of a wallet / category, as two tabs
// (BaseTabSwitcher) whose panels slide side by side (0.3s ease, the next one
// on the left in RTL). Panels have a fixed height (min(320px, 50vh)) so
// switching tabs doesn't resize the sheet. Picks are reported live through
// [onIcon] / [onColor] (the Vue update:icon / update:color events); the sheet
// stays open.
import 'package:flutter/material.dart';

import '../../constants/icons.dart' as icon_sets;
import '../../constants/palette.dart' as palette_colors;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_tab_switcher.dart';

const String _iconTab = 'icon';
const String _colorTab = 'color';
const List<TabItem> _tabs = [
  (key: _iconTab, label: 'آیکون'),
  (key: _colorTab, label: 'رنگ پس‌زمینه'),
];

const Curve _ease = Cubic(0.25, 0.1, 0.25, 1.0);

/// 'both' shows the icon and color tabs, 'icon' or 'color' only that one.
Future<void> showIconPaletteBottomSheet(
  BuildContext context, {
  String title = 'شخصی سازی ظاهر کیف پول',
  String mode = 'both',
  List<String>? icons,
  List<String>? colors,
  String? selectedIcon,
  String? selectedColor,
  ValueChanged<String>? onIcon,
  ValueChanged<String>? onColor,
}) {
  return showPoolatoSheet<void>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => IconPaletteBottomSheet(
      title: title,
      mode: mode,
      icons: icons ?? [for (final i in icon_sets.categories) i],
      colors: colors ?? [for (final c in palette_colors.colors.keys) c],
      selectedIcon: selectedIcon,
      selectedColor: selectedColor,
      onIcon: onIcon,
      onColor: onColor,
    ),
  );
}

class IconPaletteBottomSheet extends StatefulWidget {
  const IconPaletteBottomSheet({
    super.key,
    this.title = 'شخصی سازی ظاهر کیف پول',
    this.mode = 'both',
    required this.icons,
    required this.colors,
    this.selectedIcon,
    this.selectedColor,
    this.onIcon,
    this.onColor,
  });

  final String title;
  final String mode;
  final List<String> icons;
  final List<String> colors;
  final String? selectedIcon;
  final String? selectedColor;
  final ValueChanged<String>? onIcon;
  final ValueChanged<String>? onColor;

  @override
  State<IconPaletteBottomSheet> createState() => _IconPaletteBottomSheetState();
}

class _IconPaletteBottomSheetState extends State<IconPaletteBottomSheet> {
  late final List<TabItem> _shownTabs =
      widget.mode == 'both' ? _tabs : _tabs.where((t) => t.key == widget.mode).toList();
  late String _activeTab = _shownTabs.first.key;

  // the selection is kept here too: the parent's new value doesn't reach a
  // route that is already built
  late String? _icon = widget.selectedIcon;
  late String? _color = widget.selectedColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final panelHeight = MediaQuery.sizeOf(context).height * 0.5 < 320 ? MediaQuery.sizeOf(context).height * 0.5 : 320.0;
    final index = _shownTabs.indexWhere((t) => t.key == _activeTab).clamp(0, _shownTabs.length - 1);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 24, 20, space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          if (_shownTabs.length > 1) ...[
            const SizedBox(height: 24),
            BaseTabSwitcher(
              tabs: _shownTabs,
              value: _activeTab,
              onChanged: (key) => setState(() => _activeTab = key),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            height: panelHeight,
            child: ClipRect(
              child: LayoutBuilder(builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Stack(
                  children: [
                    for (var i = 0; i < _shownTabs.length; i++)
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 300),
                        curve: _ease,
                        top: 0,
                        bottom: 0,
                        width: width,
                        // RTL: the next panel is on the left
                        left: -(i - index) * width,
                        child: _shownTabs[i].key == _iconTab ? _iconSet(p, width) : _colorSet(p, width),
                      ),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  /// grid-template-columns: repeat(5, 44px); justify-content: space-between
  Widget _grid(double width, List<Widget> cells) {
    final gap = (width - 5 * 44) / 4;
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisExtent: 44,
          mainAxisSpacing: space(4),
          crossAxisSpacing: gap < 0 ? 0 : gap,
        ),
        itemCount: cells.length,
        itemBuilder: (_, i) => cells[i],
      ),
    );
  }

  Widget _iconSet(PoolatoColors p, double width) => _grid(width, [
        for (final icon in widget.icons)
          GestureDetector(
            key: ValueKey('icon-$icon'),
            onTap: () {
              setState(() => _icon = icon);
              widget.onIcon?.call(icon);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: _ease,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: icon == _icon ? p.primary : const Color(0x00000000),
              ),
              child: BaseIcon(icon, size: 24, color: icon == _icon ? const Color(0xFFFAFAFA) : p.onSurface),
            ),
          ),
      ]);

  Widget _colorSet(PoolatoColors p, double width) => _grid(width, [
        for (final color in widget.colors)
          Center(
            child: Semantics(
              label: color,
              button: true,
              child: GestureDetector(
                key: ValueKey('color-$color'),
                onTap: () {
                  setState(() => _color = color);
                  widget.onColor?.call(color);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: _ease,
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.icon(color),
                    border: Border.all(color: color == _color ? p.onSurface : const Color(0x00000000)),
                  ),
                  child: color == _color ? const BaseIcon('tick', size: 20, color: Color(0xFFFAFAFA)) : null,
                ),
              ),
            ),
          ),
      ]);
}
