// Port of components/single-instance/the-footer.vue.
// The center (+) opens the add-transaction bottom sheet route.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../router/config/route_names.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

class TheFooter extends StatelessWidget {
  const TheFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final location = GoRouterState.of(context).uri.path;
    final bottom = MediaQuery.of(context).padding.bottom;

    bool active(String path) => path == '/' ? location == '/' : location.startsWith(path);

    Widget item(String path, String icon, String label, String routeName) {
      final isActive = active(path);
      final color = isActive ? palette.primary : palette['icon'];
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.goNamed(routeName),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BaseIcon(icon, size: 25, color: color),
              SizedBox(height: space(1)),
              Text(
                label,
                style: PoolatoTypography.bodySmall.copyWith(color: isActive ? palette.primary : palette.textOnMain20),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      color: palette.surface,
      alignment: Alignment.center,
      child: Container(
        constraints: const BoxConstraints(maxWidth: kMaxWidth),
        padding: EdgeInsets.only(
          left: space(2),
          right: space(2),
          top: space(2),
          // clear of the navigation bar, with a small gap above it:
          // max(space(6), space(2) + safe-area-bottom)
          bottom: space(2) + bottom > space(6) ? space(2) + bottom : space(6),
        ),
        decoration: BoxDecoration(
          color: palette.surfaceContainer,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.r3x)),
          boxShadow: const [BoxShadow(color: Color(0x10333333), offset: Offset(0, -2), blurRadius: 3)],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            item('/', 'dashboard', 'داشبورد', RouteNames.dashboard),
            item('/transactions', 'list', 'تراکنش‌ها', RouteNames.transactions),
            Expanded(
              child: GestureDetector(
                onTap: () => context.pushNamed(RouteNames.addTransaction),
                child: BaseIcon('add-circle', size: 46, color: palette.primary),
              ),
            ),
            item('/due', 'calendar', 'رویدادها', RouteNames.due),
            item('/tools', 'tools', 'ابزار', RouteNames.tools),
          ],
        ),
      ),
    );
  }
}
