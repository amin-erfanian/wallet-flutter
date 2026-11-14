// Ports of components/general/premium-gift-modal.vue and signup-premium-modal.vue
// (same sheet, different text). Sheet routes 'premium-gift' (?gift=) and 'signup-premium'.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../constants/premium_features.dart';
import '../../router/transitions.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';

BottomSheetPage<void> premiumGiftSheetPage(GoRouterState state) => BottomSheetPage<void>(
      key: state.pageKey,
      name: state.name,
      child: PremiumGiftContent(gift: state.uri.queryParameters['gift']),
    );

BottomSheetPage<void> signupPremiumSheetPage(GoRouterState state) => BottomSheetPage<void>(
      key: state.pageKey,
      name: state.name,
      child: const PremiumGiftContent(),
    );

class PremiumGiftContent extends ConsumerWidget {
  /// null = signup-premium-modal text.
  const PremiumGiftContent({super.key, this.gift});
  final String? gift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final isDark = ref.watch(userProvider).isDarkTheme;
    final isSignup = gift == null;
    return SingleChildScrollView(
      padding: EdgeInsets.all(space(4)),
      child: Column(
        children: [
          SizedBox(height: space(4)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(isDark ? 'assets/images/logo/logo-text-dark.png' : 'assets/images/logo/logo-text-light.png', width: 140),
              Text('+',
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 46, color: isDark ? const Color(0xFFFAFAFA) : const Color(0xFF7FC97F))),
            ],
          ),
          SizedBox(height: space(4)),
          Text('تبریک!', style: PoolatoTypography.vTitleMedium.copyWith(color: p.textOnMain10)),
          SizedBox(height: space(2)),
          Text(
            isSignup ? 'حساب ویژه پولاتو پلاس یک ماهه برای شما فعال شد.' : 'به پاس قدردانی از حمایت شما',
            textAlign: TextAlign.center,
            style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
          ),
          SizedBox(height: space(1)),
          Text(
            isSignup
                ? 'میتونین از تمامی ویژگی‌های پولاتو بدون محدودیت استفاده کنین.'
                : 'اشتراک $gift پولاتو پلاس برای شما فعال شده و میتونین از تمامی امکانات پولاتو بدون محدودیت استفاده کنین',
            textAlign: TextAlign.center,
            style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
          ),
          SizedBox(height: space(4)),
          for (final item in PREMIUM_FEATURES)
            Container(
              margin: EdgeInsets.only(bottom: space(3)),
              padding: EdgeInsets.all(space(2)),
              decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
              child: Row(
                children: [
                  SizedBox(width: space(6), height: space(6), child: Center(child: BaseIcon(item['icon'] as String, size: space(5), color: p.primary))),
                  SizedBox(width: space(2)),
                  Expanded(child: Text(item['title'] as String, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10))),
                ],
              ),
            ),
          SizedBox(height: space(4)),
          BaseButton(isBlock: true, onPressed: () => Navigator.of(context).pop(), child: const Text('متوجه شدم')),
          SizedBox(height: space(4)),
        ],
      ),
    );
  }
}
