// Port of views/tools/account/change-password.vue (1.25; replaces
// views/auth/change-password-view.vue, now a main-layout page under the
// account page). The current, new and repeated password with eye toggles,
// "رمز فعلی را فراموش کرده‌ام" under the first one, and the submit button at
// the bottom. The same rules as before the redesign; errors show after the
// first failed submit. Guests are sent back to the account page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../plugins/vee_validate/rules.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'account_input.dart';

class ChangePasswordView extends ConsumerStatefulWidget {
  const ChangePasswordView({super.key});

  @override
  ConsumerState<ChangePasswordView> createState() => _ChangePasswordViewState();
}

class _ChangePasswordViewState extends ConsumerState<ChangePasswordView> {
  final _currentPassword = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final Map<String, bool> _visible = {};
  bool _showErrors = false;
  bool _isLoading = false;

  String? get _currentPasswordError =>
      validate(_currentPassword.text, 'passwordEnglish|customMin:4', 'رمز عبور فعلی');
  String? get _passwordError => validate(_password.text, 'required|passwordEnglish|customMin:4', 'رمز عبور');
  String? get _confirmPasswordError => validate(
        _confirmPassword.text,
        'required|confirmPassword:@password',
        'تکرار رمز عبور',
        params: {'@password': _password.text},
      );

  @override
  void initState() {
    super.initState();
    if (!ref.read(userProvider).isLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _backToAccount();
      });
    }
  }

  @override
  void dispose() {
    _currentPassword.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  // router.replace({ name: 'account' })
  void _backToAccount() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(RouteNames.account);
    }
  }

  Future<void> _onSubmit() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      if (_currentPasswordError != null || _passwordError != null || _confirmPasswordError != null) {
        setState(() => _showErrors = true);
        return;
      }
      await ref
          .read(userProvider.notifier)
          .changePassword({'currentPassword': _currentPassword.text, 'password': _password.text});
      if (mounted) _backToAccount();
    } catch (_) {
      // the store shows the server's error
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _field(
    PoolatoColors p, {
    required String id,
    required String label,
    required TextEditingController controller,
    required String? error,
    required Iterable<String> autofillHints,
  }) {
    final visible = _visible[id] == true;
    final showError = _showErrors && error != null;
    return AccountField(
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AccountInput(
            fieldKey: ValueKey('change-password-$id'),
            controller: controller,
            onChanged: (_) => setState(() {}),
            obscureText: !visible,
            textDirection: TextDirection.ltr,
            autofillHints: autofillHints,
            isError: showError,
            padding: EdgeInsetsDirectional.only(start: space(3.5), end: space(2)),
            append: Semantics(
              button: true,
              label: visible ? 'پنهان کردن رمز' : 'نمایش رمز',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _visible[id] = !visible),
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(child: BaseIcon(visible ? 'eye-slash' : 'eye', size: 20, color: p.onSurfaceVariant)),
                ),
              ),
            ),
          ),
          if (_showErrors && error != null)
            Padding(
              padding: EdgeInsets.fromLTRB(space(1), space(1.5), space(1), 0),
              child: Text(error, style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 18 / 12, color: p.error)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'تغییر رمز عبور', returnPath: '/tools/account'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: CustomScrollView(
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(8)),
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: EdgeInsets.all(space(4)),
                                  decoration: BoxDecoration(
                                    color: p.surfaceContainer,
                                    borderRadius: BorderRadius.circular(space(4)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      _field(
                                        p,
                                        id: 'current-password',
                                        label: 'رمز عبور فعلی',
                                        controller: _currentPassword,
                                        error: _currentPasswordError,
                                        autofillHints: const [AutofillHints.password],
                                      ),
                                      // the card's gap (4) less 2: margin-top space(-2)
                                      SizedBox(height: space(2)),
                                      Align(
                                        alignment: AlignmentDirectional.centerStart,
                                        child: GestureDetector(
                                          key: const ValueKey('change-password-forgot'),
                                          onTap: () => context.goNamed(RouteNames.forgetPasswordView),
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(horizontal: space(1)),
                                            child: Text(
                                              'رمز فعلی را فراموش کرده‌ام',
                                              style: TextStyle(
                                                fontFamily: kFontFamily,
                                                fontSize: 12,
                                                height: 16 / 12,
                                                fontWeight: FontWeight.w500,
                                                color: p['on-primary-container'],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: space(4)),
                                      _field(
                                        p,
                                        id: 'new-password',
                                        label: 'رمز عبور جدید',
                                        controller: _password,
                                        error: _passwordError,
                                        autofillHints: const [AutofillHints.newPassword],
                                      ),
                                      SizedBox(height: space(4)),
                                      _field(
                                        p,
                                        id: 'confirm-password',
                                        label: 'تکرار رمز عبور جدید',
                                        controller: _confirmPassword,
                                        error: _confirmPasswordError,
                                        autofillHints: const [AutofillHints.newPassword],
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(height: space(2)),
                                const Spacer(),
                                BaseButton(
                                  key: const ValueKey('change-password-submit'),
                                  isBlock: true,
                                  isLoading: _isLoading,
                                  onPressed: _onSubmit,
                                  child: const Text('تغییر رمز عبور'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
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
