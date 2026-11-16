// Port of components/general/confirmation-modal.vue.
// Completes with true (confirm) / false (cancel or dismissed).
// [onConfirm] runs with the submit button in its loading state (submitLoading);
// the modal closes when it completes, and stays open if it throws.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_button.dart';
import '../common/base/base_modal.dart';

enum ConfirmationVariant { normal, danger, warning }

Future<bool> showConfirmationModal(
  BuildContext context, {
  String title = 'آیا نسبت به این عملیات مطمئن هستید؟',
  String hint = '',
  String confirmText = 'تایید',
  String cancelText = 'لفو', // same text as the Vue default
  ConfirmationVariant variant = ConfirmationVariant.normal,
  bool hasActions = true,
  Future<void> Function()? onConfirm,
  Widget? extra,
}) async {
  final result = await showBaseModal<bool>(
    context,
    builder: (context) => _ConfirmationContent(
      title: title,
      hint: hint,
      confirmText: confirmText,
      cancelText: cancelText,
      variant: variant,
      hasActions: hasActions,
      onConfirm: onConfirm,
      extra: extra,
    ),
  );
  return result ?? false;
}

class _ConfirmationContent extends StatefulWidget {
  const _ConfirmationContent({
    required this.title,
    required this.hint,
    required this.confirmText,
    required this.cancelText,
    required this.variant,
    required this.hasActions,
    this.onConfirm,
    this.extra,
  });

  final String title;
  final String hint;
  final String confirmText;
  final String cancelText;
  final ConfirmationVariant variant;
  final bool hasActions;
  final Future<void> Function()? onConfirm;
  final Widget? extra;

  @override
  State<_ConfirmationContent> createState() => _ConfirmationContentState();
}

class _ConfirmationContentState extends State<_ConfirmationContent> {
  bool _loading = false;

  Future<void> _confirm() async {
    if (widget.onConfirm != null) {
      setState(() => _loading = true);
      try {
        await widget.onConfirm!();
      } catch (_) {
        // The Vue parent closes the modal only on success (v-model); on an
        // error (already toasted by the store) it stays open.
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (mounted) setState(() => _loading = false);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final submitColor = switch (widget.variant) {
      ConfirmationVariant.normal => p.primary,
      ConfirmationVariant.danger => p.error,
      ConfirmationVariant.warning => p.warning,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 272),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title),
              if (widget.hint.isNotEmpty) ...[
                SizedBox(height: space(2)),
                Text(widget.hint, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
              ],
            ],
          ),
        ),
        SizedBox(height: space(10)),
        if (widget.hasActions)
          Row(
            children: [
              Expanded(
                child: BaseButton(isBlock: true, backgroundColor: submitColor, isLoading: _loading, onPressed: _confirm, child: Text(widget.confirmText)),
              ),
              SizedBox(width: space(2)),
              Expanded(
                child: BaseButton(
                  isBlock: true,
                  backgroundColor: p.disabled,
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(widget.cancelText),
                ),
              ),
            ],
          ),
        ?widget.extra,
      ],
    );
  }
}
