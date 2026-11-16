// Port of components/general/otp-resend.vue: a 60s countdown, then a
// "ارسال مجدد" link. [resend] requests the code again; it may return false
// to skip the toast and the timer (e.g. when it navigates away), and shows
// its own errors (on a throw the link stays to retry).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../plugins/toast/toast.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class OtpResend extends StatefulWidget {
  const OtpResend({super.key, required this.resend, this.delaySeconds = 60});

  final Future<bool?> Function() resend;
  final int delaySeconds;

  @override
  State<OtpResend> createState() => _OtpResendState();
}

class _OtpResendState extends State<OtpResend> {
  int secondsLeft = 0;
  Timer? _timer;
  bool isResending = false;

  String get formattedTimeLeft {
    final minutes = secondsLeft ~/ 60;
    final seconds = '${secondsLeft % 60}'.padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    secondsLeft = widget.delaySeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => secondsLeft -= 1);
      if (secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _handleResend() async {
    if (isResending) return;
    setState(() => isResending = true);
    try {
      if (await widget.resend() == false) return;
      toast.success('کد تایید مجددا ارسال شد.');
      if (mounted) setState(_startTimer);
    } catch (_) {
      // the error is already shown; the link stays to retry
    } finally {
      if (mounted) setState(() => isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TextStyle(fontFamily: kFontFamily, fontSize: 12);
    return Padding(
      padding: const EdgeInsets.only(top: 15),
      child: secondsLeft > 0
          ? Text(
              'ارسال مجدد کد تا $formattedTimeLeft',
              textAlign: TextAlign.center,
              style: style.copyWith(color: p.textOnMain30),
            )
          : GestureDetector(
              onTap: isResending ? null : _handleResend,
              child: Opacity(
                opacity: isResending ? 0.5 : 1,
                child: Text(
                  'ارسال مجدد',
                  textAlign: TextAlign.center,
                  style: style.copyWith(color: p.primary),
                ),
              ),
            ),
    );
  }
}
