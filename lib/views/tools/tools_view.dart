// Port of views/tools/tools-view.vue (1.25 redesign): the "ابزار" header with
// round settings and profile (→ account) buttons, the Plus card and the tile
// grid. Tiles opened from the settings or account pages (or the header
// buttons) are hidden here; they stay in TOOLS_TILES for the dashboard's
// quick access. The notifications button and panel are commented out
// upstream, so they are not ported.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_header_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/scroll_fade.dart';
import '../../components/shared/plus_card.dart';
import '../../constants/tools_tiles.dart';
import '../../layout/page_layout.dart';
import '../../router/config/route_names.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

const List<String> _hiddenTiles = [
  'settings',
  'import',
  'passcode',
  'categories',
  'contacts',
  'support',
];

class ToolsView extends StatelessWidget {
  const ToolsView({super.key});

  static void _redirectTo(BuildContext context, String? redirectUrl) {
    if (redirectUrl == null) return;
    if (redirectUrl == 'transactions') {
      context.goNamed(redirectUrl, queryParameters: const {'displayType': 'statistics'});
      return;
    }
    // a main-shell page of its own, not a /tools child
    if (redirectUrl == RouteNames.budget) {
      context.goNamed(redirectUrl);
      return;
    }
    context.pushNamed(redirectUrl);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tiles = [for (final t in TOOLS_TILES) if (!_hiddenTiles.contains(t['key'])) t];

    // right to left: settings next to the title, profile at the far end
    final headerActions = [
      (key: 'settings', icon: 'settings.outline', label: 'تنظیمات', route: RouteNames.settings),
      (key: 'profile', icon: 'user.outline', label: 'پروفایل', route: RouteNames.account),
    ];

    return PageLayout(
      // stays at the top; the page fades out behind it
      header: ScrollFade(
        color: p.surface,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kMaxWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(space(6), space(6), space(6), space(2)),
              child: Row(
                children: [
                  Expanded(
                    child: Text('ابزار', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                  ),
                  SizedBox(width: space(4)),
                  for (var i = 0; i < headerActions.length; i++) ...[
                    if (i > 0) SizedBox(width: space(3)),
                    BaseHeaderButton(
                      key: ValueKey('tools-header-${headerActions[i].key}'),
                      icon: headerActions[i].icon,
                      label: headerActions[i].label,
                      onPressed: () => context.pushNamed(headerActions[i].route),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      builder: (context, insets) => SingleChildScrollView(
        padding: insets,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kMaxWidth),
            child: Padding(
              padding: EdgeInsets.all(space(6)),
              child: LayoutBuilder(builder: (context, constraints) {
                // flex-basis: calc(50% - space(3)), gap space(6)
                final width = (constraints.maxWidth - space(6)) / 2;
                return Wrap(
                  spacing: space(6),
                  runSpacing: space(6),
                  children: [
                    const PlusCard(),
                    for (final tile in tiles)
                      _ToolTile(
                        width: width,
                        tile: tile,
                        onTap: () => _redirectTo(context, tile['redirectUrl']),
                      ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.width, required this.tile, required this.onTap});
  final double width;
  final Map<String, Object?> tile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final icon = tile['icon'] as String;
    final hasRedirect = tile['redirectUrl'] != null;
    final color = Color(int.parse('FF${(tile['color'] as String).substring(1)}', radix: 16));
    final glowing = icon == 'premium';
    return GestureDetector(
      key: ValueKey('tools-tile-${tile['key']}'),
      onTap: onTap,
      child: Container(
        width: width,
        height: 190,
        padding: EdgeInsets.symmetric(horizontal: space(3)),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: hasRedirect ? color : p.disabled,
                borderRadius: BorderRadius.circular(space(4)),
                boxShadow: glowing ? const [BoxShadow(color: Color(0xAAEFBF04), offset: Offset(0, 2), blurRadius: 8)] : null,
              ),
              alignment: Alignment.center,
              child: BaseIcon(icon, size: 28, color: p.textOnMinor10),
            ),
            SizedBox(height: space(2)),
            Text(
              tile['title'] as String,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10),
            ),
            SizedBox(height: space(2)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space(1)),
              child: Text(
                tile['description'] as String,
                textAlign: TextAlign.center,
                style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
