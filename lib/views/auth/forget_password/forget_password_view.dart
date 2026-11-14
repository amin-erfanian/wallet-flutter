// Port of views/auth/forget-password/forget-password-view.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_text_input.dart';
import '../../../plugins/vee_validate/rules.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../auth_widgets.dart';

class ForgetPasswordView extends ConsumerStatefulWidget {
  const ForgetPasswordView({super.key});

  @override
  ConsumerState<ForgetPasswordView> createState() => _ForgetPasswordViewState();
}

class _ForgetPasswordViewState extends ConsumerState<ForgetPasswordView> {
  String phone = '';
  bool showErrors = false;
  bool isLoading = false;

  String? get phoneErrorMessage => validate(phone, 'required|phoneNumber', 'شماره همراه');

  Future<void> onSubmit() async {
    setState(() => isLoading = true);
    if (phoneErrorMessage != null) {
      setState(() {
        showErrors = true;
        isLoading = false;
      });
      return;
    }
    try {
      await ref.read(userProvider.notifier).forgetPassword(phone);
      if (mounted) context.push('/forget-password/reset');
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AuthPage(children: [
      const AuthTitle('برای تغییر کلمه عبور شماره همراهی که با آن در برنامه ثبت نام کردید را وارد کنید.'),
      SizedBox(height: space(5)),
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
      SizedBox(height: space(6)),
      BaseButton(size: ButtonSize.small, isBlock: true, isLoading: isLoading, onPressed: onSubmit, child: const Text('ادامه')),
    ]);
  }
}
