// Port of vue3-toastify with constants/general/plugin-configs/toast-config.js:
// rtl, top-center, colored theme, single toast, slide, autoClose 2000, no progress bar.
// Usage keeps the JS shape: toast.error('...'), toast.success('...'), toast.info(...).
import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';

import '../../theme/palette_tokens.dart';
import '../../theme/typography.dart';

enum ToastPosition { topCenter, bottomCenter }

class Toast {
  const Toast();

  void success(String message, {Duration? autoClose, ToastPosition position = ToastPosition.topCenter}) =>
      _show(message, 'success', autoClose, position);
  void error(String message, {Duration? autoClose, ToastPosition position = ToastPosition.topCenter}) =>
      _show(message, 'error', autoClose, position);
  void info(String message, {Duration? autoClose, ToastPosition position = ToastPosition.topCenter}) =>
      _show(message, 'info', autoClose, position);
  void warning(String message, {Duration? autoClose, ToastPosition position = ToastPosition.topCenter}) =>
      _show(message, 'warning', autoClose, position);

  /// Set by app.dart so toasts follow the dark theme colors ($toast-dark).
  static bool isDark = false;

  void _show(String message, String type, Duration? autoClose, ToastPosition position) {
    // multiple: false
    toastification.dismissAll(delayForAnimation: false);
    final color = (isDark ? toastDark : toastLight)[type]!;
    toastification.show(
      title: Text(
        message,
        textDirection: TextDirection.rtl,
        style: PoolatoTypography.bodyMedium.copyWith(color: Colors.white),
      ),
      style: ToastificationStyle.fillColored,
      primaryColor: color,
      backgroundColor: color,
      foregroundColor: Colors.white,
      alignment: position == ToastPosition.topCenter ? Alignment.topCenter : Alignment.bottomCenter,
      autoCloseDuration: autoClose ?? const Duration(milliseconds: 2000),
      showProgressBar: false,
      closeOnClick: true,
      showIcon: true,
      closeButton: const ToastCloseButton(showType: CloseButtonShowType.none),
      direction: TextDirection.rtl,
    );
  }
}

const toast = Toast();
