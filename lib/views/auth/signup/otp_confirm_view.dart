// Port of views/auth/signup/otp-confirm-view.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/general/otp.dart';
import '../../../components/general/otp_resend.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class OtpConfirmView extends ConsumerStatefulWidget {
  const OtpConfirmView({super.key});

  @override
  ConsumerState<OtpConfirmView> createState() => _OtpConfirmViewState();
}

class _OtpConfirmViewState extends ConsumerState<OtpConfirmView> {
  String otpCode = '';
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    // onBeforeMount: without a phone number there is nothing to verify
    final phone = ref.read(userProvider).data['phone'] as String? ?? '';
    if (phone.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => handleChangePhone());
  }

  Future<void> handleComplete([String? _]) async {
    if (isLoading) return;
    setState(() => isLoading = true);
    try {
      await ref.read(userProvider.notifier).phoneVerification(otpCode);
      if (mounted) context.go('/');
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void handleChangePhone() {
    ref.read(userProvider.notifier).resetLoginData();
    context.go('/signup');
  }

  Future<bool?> handleResend() async {
    final resent = await ref.read(userProvider.notifier).resendSignupCode();
    // the signup form is gone (app restarted), so it has to be filled again
    if (!resent) {
      if (mounted) handleChangePhone();
      return false;
    }
    if (mounted) setState(() => otpCode = '');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = ref.watch(userProvider).data['phone'] as String? ?? '';
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
      child: Column(
        children: [
          Text(
            'لطفا برای ادامه کد ارسال شده به شماره $phone را وارد کنید.',
            textAlign: TextAlign.center,
            style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20),
          ),
          SizedBox(height: space(6)),
          OtpInput(value: otpCode, onChanged: (v) => setState(() => otpCode = v), length: 5, onComplete: handleComplete),
          SizedBox(height: space(6)),
          BaseButton(size: ButtonSize.small, isBlock: true, isLoading: isLoading, onPressed: handleComplete, child: const Text('تایید')),
          OtpResend(resend: handleResend),
          SizedBox(height: space(6)),
          GestureDetector(
            onTap: handleChangePhone,
            child: Text('تغییر شماره', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30, decoration: TextDecoration.underline)),
          ),
        ],
      ),
    );
  }
}
