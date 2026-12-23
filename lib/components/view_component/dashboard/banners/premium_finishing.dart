// Ports of components/view-component/dashboard/banners/banner-card.vue and
// premium-finishing.vue: shown to Plus users with 7 days or less left (until
// dismissed; more than 7 days left clears the dismissal). تمدید اشتراک opens
// the paywall, نمایش نده hides it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../modules/event_bus/event_bus.dart';
import '../../../../stores/user/user_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/is_premium_user_utilities.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';

/// banner-card.vue
class BannerCard extends StatelessWidget {
  const BannerCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      child: child,
    );
  }
}

class PremiumFinishing extends ConsumerStatefulWidget {
  const PremiumFinishing({super.key});

  @override
  ConsumerState<PremiumFinishing> createState() => _PremiumFinishingState();
}

class _PremiumFinishingState extends ConsumerState<PremiumFinishing> {
  bool _shouldShowBanner = false;
  int _remainingDays = 0;

  Map<String, dynamic> get _banners =>
      Map<String, dynamic>.from(ref.read(userProvider).data['banners'] as Map? ?? const {});

  void _setDismissed(bool dismissed) =>
      ref.read(userProvider.notifier).patch({'banners': {..._banners, 'premiumFinishingDismissed': dismissed}});

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final isPremium = await isPremiumUser();
      if (!mounted || !isPremium) return;
      final days = getPremiumRemainingDays();
      if (days > 7) _setDismissed(false);
      if (_banners['premiumFinishingDismissed'] == true) return;
      setState(() {
        _remainingDays = days;
        _shouldShowBanner = days <= 7;
      });
    });
  }

  String get _expiryMessage {
    final days = _remainingDays;
    if (days > 1) {
      return 'اشتراک شما $days روز دیگه به اتمام می‌رسه. برای ادامه استفاده از امکانات پلاس اشتراکت رو تمدید کن.';
    }
    if (days == 1) {
      return 'اشتراک شما فردا به اتمام می‌رسه. برای ادامه استفاده از امکانات پلاس اشتراکت رو تمدید کن.';
    }
    return 'اشتراک شما کمتر از ۱ روز دیگه به اتمام می‌رسه. برای ادامه استفاده از امکانات پلاس اشتراکت رو تمدید کن.';
  }

  @override
  Widget build(BuildContext context) {
    if (!_shouldShowBanner) return const SizedBox.shrink();
    final p = context.palette;
    final message = PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20);
    return BannerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(width: 24, height: 24, child: Center(child: BaseIcon('info', size: 18, color: p['warning']))),
              SizedBox(width: space(1)),
              Expanded(
                child: Text(
                  'اشتراک پولاتو پلاس شما به زودی تموم میشه!',
                  style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600, color: p.textOnMain10),
                ),
              ),
            ],
          ),
          SizedBox(height: space(3)),
          Text(_expiryMessage, style: message),
          Text(
            'با اکانت پایه شما می‌تونین از امکانات اصلی به طور کامل و از اکثر امکانات ویژه به صورت محدود استفاده کنین.',
            style: message,
          ),
          Text(
            'با خرید اشتراک جدید، روزهای باقی‌مانده از اشتراک فعلی شما حفظ و روزهای جدید به اشتراکتون اضافه می‌شه.',
            style: message,
          ),
          SizedBox(height: space(3)),
          Row(
            children: [
              BaseButton(
                size: ButtonSize.small,
                onPressed: () => eventBus.publish(AppEvents.premiumPurchase),
                child: const Text('تمدید اشتراک'),
              ),
              SizedBox(width: space(2)),
              BaseButton(
                size: ButtonSize.small,
                backgroundColor: p.disabled,
                onPressed: () {
                  _setDismissed(true);
                  setState(() => _shouldShowBanner = false);
                },
                child: const Text('نمایش نده'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
