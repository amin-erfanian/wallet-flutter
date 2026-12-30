// Port of views/tools/premium/premium-content.vue (plans, features, buy button).
// Used by the premium page and by the PREMIUM_PURCHASE paywall sheet.
// Payment opens the gateway URL in the browser; the server redirects back with
// poolato://payment-success | payment-failed (handled in app.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_choice.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_skeleton.dart';
import '../../../constants/premium_features.dart';
import '../../../constants/premium_messages.dart';
import '../../../services/payment_service.dart' as payment_service;
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';

class PremiumContent extends ConsumerStatefulWidget {
  const PremiumContent({super.key, this.messageTitle, this.onClose, this.insets = EdgeInsets.zero});

  /// The room to leave for the page's header and end (page_layout.dart).
  final EdgeInsets insets;

  final String? messageTitle;
  final VoidCallback? onClose;

  @override
  ConsumerState<PremiumContent> createState() => _PremiumContentState();
}

class _PremiumContentState extends ConsumerState<PremiumContent> {
  List<Map<String, dynamic>>? subscriptionPlans;
  bool isGettingSubscriptions = true;
  bool isRequestingForPayment = false;
  String selectedPurchaseKey = '';

  @override
  void initState() {
    super.initState();
    fetchSubscriptionPlans();
  }

  Future<void> fetchSubscriptionPlans() async {
    setState(() => isGettingSubscriptions = true);
    try {
      final data = await payment_service.getSubscriptionPlans();
      subscriptionPlans = [for (final p in (data as List)) Map<String, dynamic>.from(p as Map)];
      if (subscriptionPlans!.isNotEmpty) selectedPurchaseKey = subscriptionPlans!.first['key'] as String;
    } catch (_) {
      subscriptionPlans = null;
    } finally {
      if (mounted) setState(() => isGettingSubscriptions = false);
    }
  }

  Map<String, dynamic>? get selectedPurchase =>
      subscriptionPlans?.where((s) => s['key'] == selectedPurchaseKey).firstOrNull;

  String get buttonExpression {
    final name = selectedPurchase?['name'];
    final price = selectedPurchase?['priceAfterDiscount'];
    if (name != null && price != null && '$name'.isNotEmpty) {
      return 'اشتراک $name - ${formatNumberWithCommas(price)} تومان';
    }
    return 'اشتراک را انتخاب کنید';
  }

  Future<void> handlePaymentRequest() async {
    setState(() => isRequestingForPayment = true);
    try {
      final response = await payment_service.requestPayment({'planKey': selectedPurchaseKey});
      final paymentUrl = response is Map ? response['paymentUrl'] as String? : null;
      if (paymentUrl != null) await launchUrl(Uri.parse(paymentUrl), mode: LaunchMode.externalApplication);
    } catch (_) {
      // http shows the error toast
    } finally {
      if (mounted) setState(() => isRequestingForPayment = false);
    }
  }

  void handleLogin() {
    widget.onClose?.call();
    context.push('/login');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final h = MediaQuery.of(context).size.height;
    final logoWidth = h <= 600 ? 140.0 : (h <= 700 ? 160.0 : 140.0);

    Widget planCard(Map<String, dynamic> purchase) {
      final active = selectedPurchaseKey == purchase['key'];
      final hasDiscount = purchase['discount'] != null && purchase['discount'] != 0 && purchase['discount'] != false;
      final monthly = (purchase['priceAfterDiscount'] as num) / (purchase['monthCount'] as num);
      return GestureDetector(
        onTap: () => setState(() => selectedPurchaseKey = purchase['key'] as String),
        child: Container(
          padding: EdgeInsets.all(space(2)),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(space(2)),
            border: Border.all(color: active ? p.primary : p.border10),
          ),
          child: Row(
            children: [
              BaseRadio<String>(
                value: purchase['key'] as String,
                groupValue: selectedPurchaseKey,
                onChanged: (v) => setState(() => selectedPurchaseKey = v),
                child: const SizedBox(),
              ),
              SizedBox(width: space(2)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${purchase['name']}:', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                        SizedBox(width: space(2)),
                        if (hasDiscount) ...[
                          Text(formatNumberWithCommas(purchase['price']),
                              style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10, decoration: TextDecoration.lineThrough)),
                          SizedBox(width: space(1)),
                          Text(formatNumberWithCommas(purchase['priceAfterDiscount']),
                              style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
                        ] else
                          Text(formatNumberWithCommas(purchase['price']), style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
                        SizedBox(width: space(1)),
                        Text('تومان', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
                      ],
                    ),
                    Text('هر ماه: ${formatNumberWithCommas(monthly)} تومان',
                        style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final plans = isGettingSubscriptions
        ? Column(children: [
            for (var i = 0; i < 3; i++) ...[if (i > 0) SizedBox(height: space(2)), const BaseSkeleton(fullWidth: true, height: 68)],
          ])
        : (subscriptionPlans?.isNotEmpty ?? false)
            ? Column(children: [
                for (var i = 0; i < subscriptionPlans!.length; i++) ...[
                  if (i > 0) SizedBox(height: space(2)),
                  planCard(subscriptionPlans![i]),
                ],
              ])
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text('دریافت طرح‌های اکانت پلاس با مشکل مواجه شد.',
                        style: PoolatoTypography.bodyMedium.copyWith(color: p.error)),
                  ),
                  SizedBox(width: space(2)),
                  GestureDetector(
                    onTap: fetchSubscriptionPlans,
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: space(0.5), horizontal: space(2)),
                      decoration: BoxDecoration(color: p.warning, borderRadius: BorderRadius.circular(space(1))),
                      child: Text('تلاش مجدد', style: PoolatoTypography.bodySmall.copyWith(color: const Color(0xFFFAFAFA))),
                    ),
                  ),
                ],
              );

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(space(4)) + EdgeInsets.only(top: widget.insets.top),
            children: [
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        user.isDarkTheme ? 'assets/images/logo/logo-text-dark.png' : 'assets/images/logo/logo-text-light.png',
                        width: logoWidth,
                      ),
                      Text('+',
                          style: TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 46,
                            color: user.isDarkTheme ? const Color(0xFFFAFAFA) : const Color(0xFF7FC97F),
                          )),
                    ],
                  ),
                  SizedBox(height: space(4)),
                  Text(
                    premiumMessageMapper[widget.messageTitle ?? 'default'] ?? premiumMessageMapper['default']!,
                    textAlign: TextAlign.center,
                    style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                  ),
                ],
              ),
              SizedBox(height: space(4)),
              plans,
              SizedBox(height: space(4)),
              Row(
                children: [
                  Expanded(child: Divider(color: p.textOnMain30, height: 1)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: space(2)),
                    child: Text('امکانات پولاتو پلاس', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                  ),
                  Expanded(child: Divider(color: p.textOnMain30, height: 1)),
                ],
              ),
              SizedBox(height: space(4)),
              for (final item in PREMIUM_FEATURES)
                Container(
                  margin: EdgeInsets.only(bottom: space(3)),
                  padding: EdgeInsets.all(space(2)),
                  decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
                  child: Row(
                    children: [
                      SizedBox(
                        width: space(6),
                        height: space(6),
                        child: Center(child: BaseIcon(item['icon'] as String, size: space(5), color: p.primary)),
                      ),
                      SizedBox(width: space(2)),
                      Expanded(child: Text(item['title'] as String, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10))),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), space(8) + widget.insets.bottom),
          decoration: BoxDecoration(
            color: p.surface,
            boxShadow: [BoxShadow(color: p.background.withValues(alpha: 0.4), offset: const Offset(0, -10), blurRadius: 10)],
          ),
          child: user.isLoggedIn
              ? BaseButton(
                  isBlock: true,
                  disabled: selectedPurchaseKey.isEmpty,
                  isLoading: isRequestingForPayment,
                  onPressed: handlePaymentRequest,
                  child: Text(buttonExpression),
                )
              : Column(
                  children: [
                    Text('برای تهیه اشتراک لطفا ابتدا وارد حساب خود شوید.',
                        style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
                    SizedBox(height: space(2)),
                    BaseButton(isBlock: true, onPressed: handleLogin, child: const Text('ورود به حساب کاربری')),
                  ],
                ),
        ),
      ],
    );
  }
}
