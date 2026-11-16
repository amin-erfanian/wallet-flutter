// Port of views/tools/passcode/passcode.vue (enable/disable + change passcode,
// biometric unlock). Turning the passcode off or changing it first asks for
// the current one (verify-passcode sheet). Turning the passcode off also turns
// biometric off: biometric is only a shortcut to the passcode.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_expansion.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_toggle.dart';
import '../../../components/common/passcode_entry.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/application/application_notifier.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/biometric_utilities.dart';
import '../../../utilities/error_reporter.dart';

class PasscodeView extends ConsumerStatefulWidget {
  const PasscodeView({super.key});

  @override
  ConsumerState<PasscodeView> createState() => _PasscodeViewState();
}

class _PasscodeViewState extends ConsumerState<PasscodeView> {
  bool isBiometricSupported = false;

  @override
  void initState() {
    super.initState();
    isBiometricAvailable().then((v) {
      if (mounted) setState(() => isBiometricSupported = v);
    });
  }

  Future<void> _openSetPasscode() async {
    final confirmed = await context.pushNamed<String>(RouteNames.setPasscode);
    if (confirmed == null) return;
    try {
      // Unlock first so the guard does not bounce to /lock when the passcode appears.
      ref.read(applicationProvider.notifier).isAppUnlocked = true;
      ref.read(userProvider.notifier).setPasscode(hashPasscode(confirmed));
    } catch (e, s) {
      reportError(e, stackTrace: s, context: {'where': 'Failed to set passcode'});
    }
  }

  /// requireVerification(action): 'disable' | 'change'
  Future<void> _requireVerification(String action) async {
    final verified = await context.pushNamed<bool>(RouteNames.verifyPasscode);
    if (verified != true || !mounted) return;
    if (action == 'disable') {
      final user = ref.read(userProvider.notifier);
      user.setPasscode(null);
      user.setBiometricEnabled(false);
    } else if (action == 'change') {
      await _openSetPasscode();
    }
  }

  void _handleSetPasscode(bool enabled) {
    if (enabled) {
      _requireVerification('disable');
    } else {
      _openSetPasscode();
    }
  }

  Future<void> _handleSetBiometric() async {
    final user = ref.read(userProvider.notifier);
    if (ref.read(userProvider).biometricEnabled) {
      user.setBiometricEnabled(false);
      return;
    }
    // Confirm the sensor works for this user before relying on it
    if (await verifyBiometric()) user.setBiometricEnabled(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final userState = ref.watch(userProvider);
    final passcode = userState.passcode;
    final enabled = passcode != null && passcode.isNotEmpty;
    final textStyle = PoolatoTypography.titleSmall.copyWith(color: p.textOnMain20);

    Widget row(Widget label, Widget trailing, {VoidCallback? onTap}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border10))),
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
            child: Row(children: [Expanded(child: label), trailing]),
          ),
        );

    return Column(
      children: [
        const BaseReturnHeader(title: 'رمز ورود', returnPath: '/tools'),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: ListView(
                padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
                children: [
                  Text('تعیین رمز عبور', style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10)),
                  SizedBox(height: space(2)),
                  Text(
                    'با تعیین رمز عبور از اطلاعات خودتون محافظت کنید. فقط شما می‌تونین با وارد کردن رمز وارد برنامه پولاتو شده و به اطلاعاتتون دسترسی پیدا کنین.',
                    style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
                  ),
                  SizedBox(height: space(5)),
                  Container(
                    padding: EdgeInsets.all(space(4)),
                    decoration: BoxDecoration(
                      color: p.surfaceContainer,
                      borderRadius: BorderRadius.circular(space(4)),
                      boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
                    ),
                    child: BaseExpansion(
                      expanded: enabled,
                      defaultExpansion: false,
                      header: Padding(
                        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
                        child: Row(
                          children: [
                            Expanded(child: Text('فعال سازی رمز عبور', style: textStyle)),
                            BaseToggle(
                              checked: enabled,
                              onChanged: (_) => _handleSetPasscode(enabled),
                            ),
                          ],
                        ),
                      ),
                      contentBelow: Column(
                        children: [
                          row(
                            Text('تغییر رمز عبور', style: textStyle),
                            Text('****', style: textStyle.copyWith(color: p.textOnMain30)),
                            onTap: () => _requireVerification('change'),
                          ),
                          if (isBiometricSupported)
                            row(
                              Text('رمز ورود بیومتریک', style: textStyle),
                              BaseToggle(
                                checked: userState.biometricEnabled,
                                onChanged: (_) => _handleSetBiometric(),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
