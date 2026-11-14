// Port of views/auth/login-view.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_text_input.dart';
import '../../plugins/vee_validate/rules.dart';
import '../../stores/user/user_notifier.dart';
import '../../sync_service/sync_service.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class LoginView extends ConsumerStatefulWidget {
  const LoginView({super.key});

  @override
  ConsumerState<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends ConsumerState<LoginView> {
  String phone = '';
  String password = '';
  bool showErrors = false;
  bool isLoading = false;

  String? get phoneErrorMessage => validate(phone, 'required|phoneNumber', 'شماره همراه');
  String? get passwordErrorMessage => validate(password, 'required|passwordEnglish|customMin:4', 'رمز عبور');

  bool get isFromIntro => GoRouterState.of(context).uri.queryParameters['from'] == 'intro';

  Future<void> onSubmit() async {
    setState(() => isLoading = true);
    if (phoneErrorMessage != null || passwordErrorMessage != null) {
      setState(() {
        showErrors = true;
        isLoading = false;
      });
      return;
    }
    try {
      await ref.read(userProvider.notifier).login({'phone': phone, 'password': password});
      initialSync();
      if (mounted) context.go('/');
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void goToSignup() => context.push(isFromIntro ? '/signup?from=intro' : '/signup');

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
                'لطفا برای ادامه اطلاعات خودتون رو وارد کنین',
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
                    autofillHints: const [AutofillHints.password],
                    hint: showErrors ? (passwordErrorMessage ?? '') : '',
                    isError: showErrors && passwordErrorMessage != null,
                    variant: InputVariant.outlined,
                  ),
                  SizedBox(height: space(3)),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: GestureDetector(
                      onTap: () => context.push('/forget-password'),
                      child: Text(
                        'رمز عبور خود را فراموش کرده‌اید؟',
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30),
                      ),
                    ),
                  ),
                  SizedBox(height: space(5)),
                  BaseButton(
                    size: ButtonSize.medium,
                    isBlock: true,
                    isLoading: isLoading,
                    onPressed: onSubmit,
                    child: const Text('ورود'),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(child: Divider(color: p.textOnMain30, height: 1)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: space(2)),
                  child: Text('حساب کاربری ندارید؟', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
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
              onPressed: goToSignup,
              child: const Text('ثبت نام'),
            ),
            if (isFromIntro)
              Padding(
                padding: EdgeInsets.only(top: space(7)),
                child: GestureDetector(
                  onTap: () => context.go('/'),
                  child: Text(
                    'ادامه دادن بدون ساخت حساب کاربری',
                    style: PoolatoTypography.bodySmall.copyWith(
                      color: p.textOnMain30,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
