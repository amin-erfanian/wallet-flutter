// Port of components/view-component/tools/resources/balance-adjustment-modal.vue.
// Asks before an edited wallet balance is recorded as a مغایرت‌گیری
// transaction. [onConfirm] runs with the confirm button loading; the modal
// closes when it completes. Completes with true when confirmed.
import 'package:flutter/widgets.dart';

import '../../../../composables/use_resource_form.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../general/confirmation_modal.dart';

String balanceAdjustmentHint(BalanceAdjustment adjustment) {
  final from = adjustment.from;
  final to = adjustment.to;
  final difference = adjustment.difference;
  final currency = adjustment.currency;
  final direction = difference > 0 ? 'افزایش' : 'کاهش';

  return 'موجودی کیف پول از ${formatNumberWithCommas(from)} به '
      '${formatNumberWithCommas(to)} $currency تغییر می‌کند. '
      'اختلاف ${formatNumberWithCommas(difference.abs())} $currency '
      '($direction) به‌صورت یک تراکنش «مغایرت‌گیری» با تاریخ امروز ثبت '
      'می‌شود، تا تراکنش‌های قبلی و مانده‌ی آن‌ها دست نخورند.';
}

Future<bool> showBalanceAdjustmentModal(
  BuildContext context,
  BalanceAdjustment adjustment, {
  required Future<void> Function() onConfirm,
}) {
  return showConfirmationModal(
    context,
    title: 'ثبت مغایرت‌گیری',
    hint: balanceAdjustmentHint(adjustment),
    confirmText: 'ثبت مغایرت‌گیری',
    cancelText: 'انصراف',
    onConfirm: onConfirm,
  );
}
