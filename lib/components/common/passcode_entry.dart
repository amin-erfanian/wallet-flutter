// Port of components/common/passcode-entry.vue: the 4-digit passcode pad
// shared by the lock screen and the verify-passcode sheet, with an optional
// biometric shortcut. The passcode is stored as SHA-256 hex (CryptoJS.SHA256).
// The fingerprint icon is the inline SVG of the Vue file, saved as
// assets/icons/biometric-fingerprint.svg.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/biometric_utilities.dart';
import '../single_instance/numpad_keyboard.dart';
import 'base/base_icon.dart';

String hashPasscode(String passcode) =>
    sha256.convert(utf8.encode(passcode)).toString();

class PasscodeEntry extends ConsumerStatefulWidget {
  const PasscodeEntry({
    super.key,
    this.title = 'رمز رو وارد کن',
    this.errorHint = '',
    this.autoBiometric = false,
    required this.onVerified,
  });

  final String title;
  final String errorHint;

  /// Open the biometric prompt as soon as the entry is shown.
  final bool autoBiometric;
  final VoidCallback onVerified;

  @override
  ConsumerState<PasscodeEntry> createState() => _PasscodeEntryState();
}

class _PasscodeEntryState extends ConsumerState<PasscodeEntry>
    with SingleTickerProviderStateMixin {
  String passcode = '';
  bool showError = false;
  bool isBiometricReady = false;
  bool _isVerified = false;
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));

  bool get canUseBiometric =>
      ref.read(userProvider).biometricEnabled && isBiometricReady;

  @override
  void initState() {
    super.initState();
    _initBiometric();
  }

  Future<void> _initBiometric() async {
    if (!ref.read(userProvider).biometricEnabled) return;
    final ready = await isBiometricAvailable();
    if (!mounted) return;
    setState(() => isBiometricReady = ready);
    if (widget.autoBiometric && ready) tryBiometric();
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _succeed() {
    if (_isVerified) return;
    _isVerified = true;
    widget.onVerified();
  }

  Future<void> tryBiometric() async {
    // Cancelling the prompt leaves the numpad for passcode entry
    final ok = await verifyBiometric(negativeButtonText: 'استفاده از رمز');
    if (ok && mounted) _succeed();
  }

  void addDigit(int digit) {
    if (passcode.length >= 4) return;
    setState(() {
      passcode += '$digit';
      showError = false;
    });
    if (passcode.length == 4) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!mounted || passcode.length != 4) return;
        if (hashPasscode(passcode) == ref.read(userProvider).passcode) {
          _succeed();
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
        if (passcode.isNotEmpty) {
          passcode = passcode.substring(0, passcode.length - 1);
        }
        showError = false;
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 32),
                child: Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: PoolatoTypography.labelMedium.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 28 / 18,
                      color: p.textOnMain10),
                ),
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
                        child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                                color: p.primary, shape: BoxShape.circle)),
                      ),
                    ],
                  ],
                ),
              ),
              if (ref.watch(userProvider).biometricEnabled && isBiometricReady)
                Padding(
                  padding: EdgeInsets.only(top: space(8)),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: tryBiometric,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                          vertical: space(2), horizontal: space(4)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BaseIcon('biometric-fingerprint',
                              size: 24, color: p.primary),
                          SizedBox(width: space(2)),
                          Text(
                            'ورود با بیومتریک',
                            style: PoolatoTypography.labelMedium.copyWith(
                                fontWeight: FontWeight.w600, color: p.primary),
                          ),
                        ],
                      ),
                    ),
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
                    final dx = (t == 0 || t == 1)
                        ? 0.0
                        : ((t * 10).floor().isOdd ? -8.0 : 8.0);
                    return Transform.translate(
                        offset: Offset(dx, 0), child: child);
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('رمز وارد شده اشتباهه! لطفا دوباره امتحان کن.',
                          style: PoolatoTypography.bodySmall
                              .copyWith(color: p.textOnMain20)),
                      if (widget.errorHint.isNotEmpty)
                        Text(
                          widget.errorHint,
                          textAlign: TextAlign.center,
                          style: PoolatoTypography.bodySmall
                              .copyWith(fontSize: 10, color: p.textOnMain30),
                        ),
                    ],
                  ),
                )
              : null,
        ),
        NumpadKeyboard(onDigit: addDigit, onDelete: deleteDigit),
      ],
    );
  }
}
