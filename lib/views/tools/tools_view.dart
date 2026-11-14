// Port of views/tools/tools-view.vue: profile header + tiles grid.
// The in-page profile (currentPage === 'profile', slide-up) is the `profile` route;
// ?currentPage=profile (auth layout close, dashboard user icon) opens it on load.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/general/profile_avatar.dart';
import '../../constants/tools_tiles.dart';
import '../../router/config/route_names.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/is_premium_user_utilities.dart';

class ToolsView extends ConsumerStatefulWidget {
  const ToolsView({super.key});

  @override
  ConsumerState<ToolsView> createState() => _ToolsViewState();
}

class _ToolsViewState extends ConsumerState<ToolsView> {
  bool isPremium = false;

  @override
  void initState() {
    super.initState();
    isPremiumUser().then((value) {
      if (mounted) setState(() => isPremium = value);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (GoRouterState.of(context).uri.queryParameters['currentPage'] == 'profile') {
        context.pushNamed(RouteNames.profile);
      }
    });
  }

  void redirectTo(String? redirectUrl) {
    if (redirectUrl == null) return;
    if (redirectUrl == 'transactions') {
      context.goNamed(redirectUrl, queryParameters: const {'displayType': 'statistics'});
      return;
    }
    if (redirectUrl == RouteNames.budget) {
      context.goNamed(redirectUrl);
      return;
    }
    context.pushNamed(redirectUrl);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final profile = ref.watch(userProvider).profile;

    final days = getPremiumRemainingDays();
    final accountType = isPremium ? 'اکانت ویژه' : 'اکانت پایه';
    final expiry = !isPremium ? '' : (days > 0 ? '($days روز باقی‌مانده)' : '(کمتر از ۱ روز باقی‌مانده)');

    return ColoredBox(
      color: p.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              GestureDetector(
                onTap: () => context.pushNamed(RouteNames.profile),
                child: Container(
                  padding: EdgeInsets.all(space(4)),
                  decoration: BoxDecoration(
                    color: p.surfaceContainer,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(Radii.r3x)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ProfileAvatar(gender: profile['gender'] as String? ?? 'male', isPremium: isPremium),
                      SizedBox(width: space(4)),
                      Column(
                        children: [
                          Text(
                            (profile['firstName'] as String?)?.isNotEmpty == true ? profile['firstName'] as String : 'نام',
                            style: PoolatoTypography.labelLarge.copyWith(color: p.textOnMain10),
                          ),
                          SizedBox(height: space(1)),
                          Row(
                            children: [
                              Text(accountType, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                              SizedBox(width: space(1)),
                              Text(expiry, style: TextStyle(fontFamily: kFontFamily, fontSize: 10, color: p.textOnMain30)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(space(6)),
                child: Wrap(
                  spacing: space(6),
                  runSpacing: space(6),
                  children: [
                    for (final tile in TOOLS_TILES)
                      LayoutBuilder(builder: (context, _) {
                        final width = (MediaQuery.of(context).size.width.clamp(0, kMaxWidth) - space(12) - space(6)) / 2;
                        return _ToolTile(
                          width: width,
                          tile: tile,
                          onTap: () => redirectTo(tile['redirectUrl']),
                        );
                      }),
                  ],
                ),
              ),
            ],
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
