// Port of views/auth/forget-password/reset-password-view.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_text_input.dart';
import '../../../components/general/otp.dart';
import '../../../components/general/otp_resend.dart';
import '../../../plugins/vee_validate/rules.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../auth_widgets.dart';

class ResetPasswordView extends ConsumerStatefulWidget {
  const ResetPasswordView({super.key});

  @override
  ConsumerState<ResetPasswordView> createState() => _ResetPasswordViewState();
}

class _ResetPasswordViewState extends ConsumerState<ResetPasswordView> {
  String code = '';
  String password = '';
  String confirmPasswordValue = '';
  bool showErrors = false;
  bool isLoading = false;

  String? get codeErrorMessage => validate(code, 'required|length:5', 'کد ارسال شده');
  String? get passwordErrorMessage => validate(password, 'required|passwordEnglish|customMin:4', 'رمز عبور');
  String? get confirmPasswordErrorMessage =>
      validate(confirmPasswordValue, 'required|confirmPassword:@password', 'تکرار رمز عبور', params: {'@password': password});

  @override
  void initState() {
    super.initState();
    final phone = ref.read(userProvider).data['phone'] as String? ?? '';
    if (phone.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => handleChangePhone());
  }

  Future<void> handleSubmit() async {
    setState(() => isLoading = true);
    if (codeErrorMessage != null || passwordErrorMessage != null || confirmPasswordErrorMessage != null) {
      setState(() {
        showErrors = true;
        isLoading = false;
      });
      return;
    }
    try {
      await ref.read(userProvider.notifier).resetPassword({
        'phone': ref.read(userProvider).data['phone'],
        'code': code,
        'password': password,
      });
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void handleChangePhone() {
    ref.read(userProvider.notifier).resetLoginData();
    context.go('/forget-password');
  }

  Future<bool?> handleResend() async {
    final phone = ref.read(userProvider).data['phone'] as String? ?? '';
    await ref.read(userProvider.notifier).forgetPassword(phone);
    if (mounted) setState(() => code = '');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = ref.watch(userProvider).data['phone'] as String? ?? '';
    return AuthPage(children: [
      AuthTitle('لطفا برای تغییر کلمه عبور کد ارسال شده به شماره $phone و کلمه عبور جدید را وارد کنید.'),
      gapColumn([
        OtpInput(value: code, onChanged: (v) => setState(() => code = v), length: 5),
        if (showErrors && codeErrorMessage != null)
          Text(codeErrorMessage!, style: PoolatoTypography.bodySmall.copyWith(color: p.error)),
        BasePasswordInput(
          value: password,
          onChanged: (v) => setState(() => password = v),
          placeholder: 'رمز عبور جدید',
          autofillHints: const [AutofillHints.newPassword],
          hint: showErrors ? (passwordErrorMessage ?? '') : '',
          isError: showErrors && passwordErrorMessage != null,
          variant: InputVariant.outlined,
        ),
        BasePasswordInput(
          value: confirmPasswordValue,
          onChanged: (v) => setState(() => confirmPasswordValue = v),
          placeholder: 'تکرار رمز عبور',
          autofillHints: const [AutofillHints.newPassword],
          hint: showErrors ? (confirmPasswordErrorMessage ?? '') : '',
          isError: showErrors && confirmPasswordErrorMessage != null,
          variant: InputVariant.outlined,
        ),
        BaseButton(size: ButtonSize.small, isBlock: true, isLoading: isLoading, onPressed: handleSubmit, child: const Text('تایید')),
      ], space(4)),
      OtpResend(resend: handleResend),
      SizedBox(height: space(6)),
      AuthLink('تغییر شماره', onTap: handleChangePhone),
    ]);
  }
}
