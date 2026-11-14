// Port of views/auth/change-password-view.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_text_input.dart';
import '../../plugins/vee_validate/rules.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/typography.dart';
import 'auth_widgets.dart';

class ChangePasswordView extends ConsumerStatefulWidget {
  const ChangePasswordView({super.key});

  @override
  ConsumerState<ChangePasswordView> createState() => _ChangePasswordViewState();
}

class _ChangePasswordViewState extends ConsumerState<ChangePasswordView> {
  String currentPassword = '';
  String password = '';
  String confirmPasswordValue = '';
  bool showErrors = false;
  bool isLoading = false;

  String? get currentPasswordErrorMessage =>
      validate(currentPassword, 'passwordEnglish|customMin:4', 'رمز عبور فعلی');
  String? get passwordErrorMessage => validate(password, 'required|passwordEnglish|customMin:4', 'رمز عبور');
  String? get confirmPasswordErrorMessage =>
      validate(confirmPasswordValue, 'required|confirmPassword:@password', 'تکرار رمز عبور', params: {'@password': password});

  @override
  void initState() {
    super.initState();
    if (!ref.read(userProvider).isLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => context.go('/tools'));
    }
  }

  Future<void> onSubmit() async {
    setState(() => isLoading = true);
    if (currentPasswordErrorMessage != null || passwordErrorMessage != null || confirmPasswordErrorMessage != null) {
      setState(() {
        showErrors = true;
        isLoading = false;
      });
      return;
    }
    try {
      await ref.read(userProvider.notifier).changePassword({'currentPassword': currentPassword, 'password': password});
      if (mounted) context.go('/tools');
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(String value, ValueChanged<String> onChanged, String placeholder, String? error, Iterable<String> hints) =>
        BasePasswordInput(
          value: value,
          onChanged: onChanged,
          placeholder: placeholder,
          autofillHints: hints,
          hint: showErrors ? (error ?? '') : '',
          isError: showErrors && error != null,
          variant: InputVariant.outlined,
        );

    return AuthPage(children: [
      const AuthTitle('تغییر کلمه عبور'),
      SizedBox(height: space(5)),
      gapColumn([
        field(currentPassword, (v) => setState(() => currentPassword = v), 'رمز عبور فعلی', currentPasswordErrorMessage,
            const [AutofillHints.password]),
        field(password, (v) => setState(() => password = v), 'رمز عبور جدید', passwordErrorMessage,
            const [AutofillHints.newPassword]),
        field(confirmPasswordValue, (v) => setState(() => confirmPasswordValue = v), 'تکرار رمز عبور',
            confirmPasswordErrorMessage, const [AutofillHints.newPassword]),
        BaseButton(size: ButtonSize.small, isBlock: true, isLoading: isLoading, onPressed: onSubmit, child: const Text('ذخیره')),
      ], space(3)),
    ]);
  }
}
