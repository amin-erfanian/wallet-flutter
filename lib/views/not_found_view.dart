// Port of views/not-found-view.vue (go_router errorBuilder).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/poolato_colors.dart';
import '../theme/typography.dart';

class NotFoundView extends StatelessWidget {
  const NotFoundView({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.surface,
      body: Center(
        child: Padding(
          // + var(--safe-area-bottom) at the bottom
          padding: EdgeInsets.all(space(5)).copyWith(
            bottom: space(5) + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('404', style: TextStyle(fontSize: 110, color: palette.containerBackground, fontWeight: FontWeight.w900)),
              SizedBox(height: space(10)),
              Text('صفحه مورد نظر پیدا نشد', style: PoolatoTypography.bodyLarge.copyWith(color: palette.textOnMain20)),
              SizedBox(height: space(10)),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: palette.primary),
                  onPressed: () => context.go('/'),
                  child: const Text('بازگشت به صفحه اصلی'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
