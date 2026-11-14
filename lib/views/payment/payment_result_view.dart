// Ports of views/payment/success.vue and failed.vue (same layout, two variants).
// success also refreshes the premium token (paymentService.getPremiumToken).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../services/payment_service.dart' as payment_service;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class PaymentResultView extends StatefulWidget {
  const PaymentResultView({super.key, required this.success});
  final bool success;

  @override
  State<PaymentResultView> createState() => _PaymentResultViewState();
}

class _PaymentResultViewState extends State<PaymentResultView> {
  @override
  void initState() {
    super.initState();
    if (widget.success) {
      payment_service.getPremiumToken().then((tokenData) {
        final premiumToken = tokenData is Map ? tokenData['premiumToken'] : null;
        if (premiumToken != null) localStorage.setItem('premium-token', premiumToken);
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = MediaQuery.of(context).size.height;
    final color = widget.success ? p.success : p.error;
    final circle = h <= 600 ? 80.0 : (h <= 700 ? 100.0 : 120.0);
    final icon = h <= 600 ? 48.0 : (h <= 700 ? 56.0 : 64.0);
    final small = h <= 700;

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          Container(height: 40 + MediaQuery.of(context).padding.top, width: double.infinity, color: color),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(vertical: space(16), horizontal: space(8)),
                  child: Column(
                    children: [
                      Container(
                        width: circle,
                        height: circle,
                        margin: EdgeInsets.only(bottom: space(4)),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: BaseIcon(widget.success ? 'tick' : 'close-circle', size: icon, color: color),
                      ),
                      SizedBox(height: space(6)),
                      Text(
                        widget.success ? 'پرداخت با موفقیت انجام شد' : 'پرداخت ناموفق بود',
                        textAlign: TextAlign.center,
                        style: (small ? PoolatoTypography.titleMedium : PoolatoTypography.titleLarge)
                            .copyWith(color: p.textOnMain10, height: 1.4),
                      ),
                      SizedBox(height: space(6)),
                      Text(
                        widget.success
                            ? 'اشتراک پولاتو پلاس شما فعال شد و می‌توانید از تمام امکانات آن استفاده کنید.'
                            : 'متأسفانه پرداخت شما انجام نشد. لطفاً دوباره تلاش کنید یا با پشتیبانی تماس بگیرید.',
                        textAlign: TextAlign.center,
                        style: (small ? PoolatoTypography.bodyMedium : PoolatoTypography.bodyLarge)
                            .copyWith(color: p.textOnMain40, height: 1.6),
                      ),
                      SizedBox(height: space(6)),
                      BaseButton(isBlock: true, onPressed: () => context.go('/'), child: const Text('بازگشت به صفحه اصلی')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
