// Port of layout/auth.layout.vue.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../components/common/base/base_icon.dart';
import '../config/app_info.dart';
import '../router/config/route_names.dart';
import '../theme/poolato_colors.dart';
import '../theme/typography.dart';

class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = GoRouterState.of(context);
    final isFromIntro = state.uri.queryParameters['from'] == 'intro';
    final screenHeight = MediaQuery.of(context).size.height;

    return ColoredBox(
      color: palette.surfaceContainer,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            height: screenHeight * 0.3 < 230 ? screenHeight * 0.3 : 230,
            color: palette.primary,
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Stack(
                children: [
                  Center(
                    child: Padding(
                      padding: EdgeInsets.only(top: space(6)),
                      child: Image.asset('assets/images/logo/logo-text-dark.png', width: 200),
                    ),
                  ),
                  if (!isFromIntro)
                    Positioned(
                      left: 10,
                      top: MediaQuery.of(context).padding.top + 12,
                      child: GestureDetector(
                        onTap: () => context.goNamed(
                          RouteNames.tools,
                          queryParameters: const {'currentPage': 'profile'},
                        ),
                        child: const SizedBox(
                          width: 24,
                          height: 24,
                          child: Center(child: BaseIcon('close', size: 18, color: Color(0xFFFAFAFA))),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: child),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: space(3)),
                        child: Text(
                          'نسخه $appVersion',
                          style: PoolatoTypography.caption.copyWith(color: palette.textOnMain20),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
