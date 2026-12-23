// Port of components/view-component/dashboard/widgets/quick-access.vue: up to
// four tools tiles (the user's pick, else the defaults) as round shortcuts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../constants/tools_tiles.dart';
import '../../../../router/config/route_names.dart';
import '../../../../stores/user/user_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../common/base/base_icon.dart';
import 'widget_card.dart';

/// The tiles the widget shows, in the picked order.
List<Map<String, Object?>> quickAccessItems(Object? quickAccessTools) {
  final selectedKeys = quickAccessTools is List && quickAccessTools.isNotEmpty
      ? [for (final k in quickAccessTools) '$k']
      : DEFAULT_QUICK_ACCESS_TILE_KEYS;
  final toolMap = {for (final tool in TOOLS_TILES) tool['key']: tool};
  return [
    for (final key in selectedKeys)
      if (toolMap[key] != null) toolMap[key]!,
  ].take(MAX_QUICK_ACCESS_ITEMS).toList();
}

Color tileColor(Object? code) => Color(int.parse('FF${'$code'.substring(1)}', radix: 16));

/// Opens a tile's page (router.push({ name: redirectUrl })).
void openToolTile(BuildContext context, Object? redirectUrl) {
  final name = '$redirectUrl';
  // a main-shell page of its own, not a /tools child
  if (name == RouteNames.budget) {
    context.goNamed(name);
  } else {
    context.pushNamed(name);
  }
}

class QuickAccessWidget extends ConsumerWidget {
  const QuickAccessWidget({super.key, this.onOpenActions});

  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final items = quickAccessItems(ref.watch(userProvider).data['quickAccessTools']);
    return WidgetCard(
      widgetKey: 'quick-access',
      title: 'دسترسی سریع',
      onOpenActions: onOpenActions,
      child: LayoutBuilder(
        builder: (context, constraints) => ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              // flex: 1 0 0 items fill the row when they fit
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) SizedBox(width: space(2)),
                    _item(context, p, items[i]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, PoolatoColors p, Map<String, Object?> item) => GestureDetector(
        key: ValueKey('quick-access-${item['key']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => openToolTile(context, item['redirectUrl']),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(2)),
          child: Column(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tileColor(item['color']), borderRadius: BorderRadius.circular(space(4))),
                child: BaseIcon('${item['icon']}', size: 22, color: const Color(0xFFFAFAFA)),
              ),
              SizedBox(height: space(2)),
              Text(
                '${item['title']}',
                softWrap: false,
                textAlign: TextAlign.center,
                style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10),
              ),
            ],
          ),
        ),
      );
}
