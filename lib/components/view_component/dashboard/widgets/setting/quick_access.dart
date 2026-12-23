// Port of components/view-component/dashboard/widgets/setting/quick-access.vue:
// picks up to four tools tiles for the quick-access widget; each tap saves.
// Keys of tiles that no longer exist (e.g. premium) are dropped, so they do
// not silently count towards the limit.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../constants/tools_tiles.dart';
import '../../../../../plugins/toast/toast.dart';
import '../../../../../stores/user/user_notifier.dart';
import '../../../../../theme/poolato_colors.dart';
import '../../../../../theme/typography.dart';
import '../../../../common/base/base_icon.dart';
import '../quick_access.dart' show tileColor;
import 'layout.dart';

class QuickAccessSettings extends ConsumerStatefulWidget {
  const QuickAccessSettings({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<QuickAccessSettings> createState() => _QuickAccessSettingsState();
}

class _QuickAccessSettingsState extends ConsumerState<QuickAccessSettings> {
  static final Set<Object?> _tileKeys = {for (final tile in TOOLS_TILES) tile['key']};

  late List<String> _selection = [
    for (final key in ref.read(userProvider).data['quickAccessTools'] as List? ?? const [])
      if (_tileKeys.contains(key)) '$key',
  ];

  bool _isSelected(Object? key) => _selection.contains(key);

  void _toggleTile(String key) {
    final index = _selection.indexOf(key);
    if (index != -1) {
      setState(() => _selection = [..._selection]..removeAt(index));
    } else {
      if (_selection.length >= MAX_QUICK_ACCESS_ITEMS) {
        toast.info('حداکثر ۴ میانبر می‌توانید انتخاب کنید.');
        return;
      }
      setState(() => _selection = [..._selection, key]);
    }
    ref.read(userProvider.notifier).setQuickAccessTools(_selection);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return WidgetSettingLayout(
      title: 'تنظیمات دسترسی سریع',
      onClose: widget.onClose,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'چهار میانبر دلخواه را برای نمایش در ویجت انتخاب کنید.',
                  style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(vertical: space(0.5), horizontal: space(2)),
                decoration: BoxDecoration(color: p.border10, borderRadius: BorderRadius.circular(Radii.r1x)),
                child: Text(
                  '${_selection.length} از $MAX_QUICK_ACCESS_ITEMS',
                  style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20),
                ),
              ),
            ],
          ),
          SizedBox(height: space(4)),
          LayoutBuilder(builder: (context, constraints) {
            // flex: 1 1 calc(50% - space(3)), at least 240px
            final half = (constraints.maxWidth - space(3)) / 2;
            final width = half >= 240 ? half : constraints.maxWidth;
            return Wrap(
              spacing: space(3),
              runSpacing: space(3),
              children: [for (final tile in TOOLS_TILES) _tile(p, tile, width)],
            );
          }),
        ],
      ),
    );
  }

  Widget _tile(PoolatoColors p, Map<String, Object?> tile, double width) {
    final selected = _isSelected(tile['key']);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey('quick-access-setting-${tile['key']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggleTile('${tile['key']}'),
        child: Container(
          width: width,
          padding: EdgeInsets.all(space(3)),
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(const Color(0x14008FD5), p.surfaceContainer)
                : p.surfaceContainer,
            border: Border.all(color: selected ? p.primary : p['border-20']),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Stack(
            // the badge is placed from the tile's edge, outside its padding
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tileColor(tile['color']), borderRadius: BorderRadius.circular(Radii.r4x)),
                    child: BaseIcon('${tile['icon']}', size: 26, color: const Color(0xFFFFFFFF)),
                  ),
                  SizedBox(height: space(2)),
                  Text(
                    '${tile['title']}',
                    style: PoolatoTypography.bodyMedium.copyWith(color: selected ? p.primary : p.textOnMain10),
                  ),
                  SizedBox(height: space(1)),
                  Text('${tile['description']}', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                ],
              ),
              if (selected)
                Positioned(
                  top: space(2) - space(3),
                  left: space(2) - space(3),
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: space(0.5), horizontal: space(1.5)),
                    decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(Radii.r2x)),
                    child: Text(
                      'انتخاب شده',
                      style: PoolatoTypography.bodySmall.copyWith(color: const Color(0xFFFFFFFF)),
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
