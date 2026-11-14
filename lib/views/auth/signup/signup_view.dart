// Port of views/auth/signup/signup-view.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_text_input.dart';
import '../../../plugins/vee_validate/rules.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class SignupView extends ConsumerStatefulWidget {
  const SignupView({super.key});

  @override
  ConsumerState<SignupView> createState() => _SignupViewState();
}

class _SignupViewState extends ConsumerState<SignupView> {
  String phone = '';
  String password = '';
  String confirmPasswordValue = '';
  bool showErrors = false;
  bool isLoading = false;

  String? get phoneErrorMessage => validate(phone, 'required|phoneNumber', 'شماره همراه');
  String? get passwordErrorMessage => validate(password, 'required|passwordEnglish|customMin:4', 'رمز عبور');
  String? get confirmPasswordErrorMessage =>
      validate(confirmPasswordValue, 'required|confirmPassword:@password', 'تکرار رمز عبور', params: {'@password': password});

  bool get isFromIntro => GoRouterState.of(context).uri.queryParameters['from'] == 'intro';

  Future<void> onSubmit() async {
    setState(() => isLoading = true);
    if (phoneErrorMessage != null || passwordErrorMessage != null || confirmPasswordErrorMessage != null) {
      setState(() {
        showErrors = true;
        isLoading = false;
      });
      return;
    }
    try {
      // signup-view.vue sent `name: name.value` (window.name, i.e. '').
      await ref.read(userProvider.notifier).signup({'phone': phone, 'name': '', 'password': password});
      if (mounted) context.push('/signup/confirm');
    } catch (_) {
      // userStore.signup already showed the toast
      if (mounted) setState(() => isLoading = false);
    }
  }

  void goToLogin() => context.push(isFromIntro ? '/login?from=intro' : '/login');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
      child: AutofillGroup(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: space(4)),
              child: Text(
                'با ساخت حساب کاربری و ورود به اون می‌تونین به همه امکانات پولاتو دسترسی داشته باشین',
                textAlign: TextAlign.center,
                style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(vertical: space(5)),
              child: Column(
                children: [
                  BaseTextInput(
                    value: phone,
                    onChanged: (v) => setState(() => phone = v),
                    placeholder: 'شماره همراه',
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.username],
                    hint: showErrors ? (phoneErrorMessage ?? '') : '',
                    hintBackground: p.surfaceContainer,
                    isError: showErrors && phoneErrorMessage != null,
                    variant: InputVariant.outlined,
                    supportsPersianDigits: true,
                    isNumber: true,
                  ),
                  SizedBox(height: space(3)),
                  BasePasswordInput(
                    value: password,
                    onChanged: (v) => setState(() => password = v),
                    placeholder: 'رمز عبور',
                    hint: showErrors ? (passwordErrorMessage ?? '') : '',
                    isError: showErrors && passwordErrorMessage != null,
                    variant: InputVariant.outlined,
                  ),
                  SizedBox(height: space(3)),
                  BasePasswordInput(
                    value: confirmPasswordValue,
                    onChanged: (v) => setState(() => confirmPasswordValue = v),
                    placeholder: 'تکرار رمز عبور',
                    hint: showErrors ? (confirmPasswordErrorMessage ?? '') : '',
                    isError: showErrors && confirmPasswordErrorMessage != null,
                    variant: InputVariant.outlined,
                  ),
                  SizedBox(height: space(5)),
                  BaseButton(size: ButtonSize.medium, isBlock: true, isLoading: isLoading, onPressed: onSubmit, child: const Text('ثبت نام')),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(child: Divider(color: p.textOnMain30, height: 1)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: space(2)),
                  child: Text('قبلا ثبت نام کردی؟', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                ),
                Expanded(child: Divider(color: p.textOnMain30, height: 1)),
              ],
            ),
            SizedBox(height: space(5)),
            BaseButton(
              size: ButtonSize.medium,
              isBlock: true,
              disabled: isLoading,
              backgroundColor: p.secondary,
              onPressed: goToLogin,
              child: const Text('ورود'),
            ),
            if (isFromIntro)
              Padding(
                padding: EdgeInsets.only(top: space(7)),
                child: GestureDetector(
                  onTap: () => context.go('/'),
                  child: Text(
                    'ادامه دادن بدون ساخت حساب کاربری',
                    style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30, decoration: TextDecoration.underline),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
