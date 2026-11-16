// Port of views/lock-view.vue: a full-screen PasscodeEntry (with the
// biometric prompt opened right away when enabled).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../components/common/passcode_entry.dart';
import '../stores/application/application_notifier.dart';
import '../theme/poolato_colors.dart';
import '../theme/typography.dart';

export '../components/common/passcode_entry.dart' show hashPasscode;

class LockView extends ConsumerWidget {
  const LockView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return ColoredBox(
      color: p.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: PasscodeEntry(
            title: 'رمز رو وارد کن',
            errorHint:
                'رمز عبور رو فراموش کردی؟ با پشتیبانی تماس بگیر (تلگرام یا بله poolato_wallet@)',
            autoBiometric: true,
            onVerified: () {
              ref.read(applicationProvider.notifier).isAppUnlocked = true;
              final redirectPath =
                  GoRouterState.of(context).uri.queryParameters['redirectPath'] ??
                      '/';
              context.go(redirectPath);
            },
          ),
        ),
      ),
    );
  }
}
