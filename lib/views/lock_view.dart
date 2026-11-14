// Port of views/lock-view.vue. The passcode is stored as SHA-256 hex (CryptoJS.SHA256).
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../components/single_instance/numpad_keyboard.dart';
import '../stores/application/application_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../theme/poolato_colors.dart';
import '../theme/typography.dart';

String hashPasscode(String passcode) => sha256.convert(utf8.encode(passcode)).toString();

class LockView extends ConsumerStatefulWidget {
  const LockView({super.key});

  @override
  ConsumerState<LockView> createState() => _LockViewState();
}

class _LockViewState extends ConsumerState<LockView> with SingleTickerProviderStateMixin {
  String passcode = '';
  bool showError = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void addDigit(int digit) {
    if (passcode.length >= 4) return;
    setState(() {
      passcode += '$digit';
      showError = false;
    });
    if (passcode.length == 4) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        if (hashPasscode(passcode) == ref.read(userProvider).passcode) {
          final redirectPath = GoRouterState.of(context).uri.queryParameters['redirectPath'] ?? '/';
          ref.read(applicationProvider.notifier).isAppUnlocked = true;
          context.go(redirectPath);
        } else {
          setState(() {
            showError = true;
            passcode = '';
          });
          _shake.forward(from: 0);
        }
      });
    }
  }

  void deleteDigit() => setState(() {
        if (passcode.isNotEmpty) passcode = passcode.substring(0, passcode.length - 1);
        showError = false;
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: Column(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 32),
                      child: Text('رمز رو وارد کن',
                          style: PoolatoTypography.labelMedium.copyWith(fontWeight: FontWeight.w600, height: 28 / 18, color: p.textOnMain10)),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 4; i++) ...[
                            if (i > 1) SizedBox(width: space(4)),
                            AnimatedOpacity(
                              duration: const Duration(milliseconds: 200),
                              opacity: passcode.length >= i ? 1 : 0.4,
                              child: Container(width: 24, height: 24, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 60,
                child: showError
                    ? AnimatedBuilder(
                        animation: _shake,
                        builder: (context, child) {
                          final t = _shake.value;
                          // keyframes: ±8px, 10 steps, ease-in-out
                          final dx = (t == 0 || t == 1) ? 0.0 : ((t * 10).floor().isOdd ? -8.0 : 8.0);
                          return Transform.translate(offset: Offset(dx, 0), child: child);
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('رمز وارد شده اشتباهه! لطفا دوباره امتحان کن.',
                                style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                            Text(
                              'رمز عبور رو فراموش کردی؟ با پشتیبانی تماس بگیر (تلگرام یا بله poolato_wallet@)',
                              textAlign: TextAlign.center,
                              style: PoolatoTypography.bodySmall.copyWith(fontSize: 10, color: p.textOnMain30),
                            ),
                          ],
                        ),
                      )
                    : null,
              ),
              NumpadKeyboard(onDigit: addDigit, onDelete: deleteDigit),
            ],
          ),
        ),
      ),
    );
  }
}
