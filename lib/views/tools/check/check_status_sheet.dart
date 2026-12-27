// Port of views/tools/check/check-status-sheet.vue: picks a check's status,
// each with its colour and what it means. Also what the check's page and the
// due page share around it: the badge, and the question asked before a
// status change that deletes the recorded transaction.
import 'package:flutter/material.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../constants/check.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

/// A status's or a type's badge, in its own colours.
class CheckBadge extends StatelessWidget {
  const CheckBadge({super.key, required this.colorKey, required this.text});

  final String colorKey;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
      decoration: BoxDecoration(
        color: p.checkBadge('$colorKey-bg'),
        borderRadius: BorderRadius.circular(Radii.r1x),
      ),
      child: Text(
        text,
        softWrap: false,
        style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.checkBadge('$colorKey-fg')),
      ),
    );
  }
}

/// 'دریافتی' or 'پرداختی'
String checkTypeLabel(Object? type) => type == 'income' ? 'دریافتی' : 'پرداختی';

/// Asked before a status change that deletes the check's transaction.
Future<void> confirmCheckStatusChange(
  BuildContext context, {
  String hint = 'تراکنش ثبت شده‌ی این چک حذف و مبلغش به حساب برمی‌گردد.',
  required Future<void> Function() onConfirm,
}) =>
    showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'وضعیت چک تغییر کند؟',
      hint: hint,
      confirmText: 'تغییر وضعیت',
      cancelText: 'انصراف',
      onConfirm: onConfirm,
    );

Future<String?> showCheckStatusSheet(BuildContext context, {Object? selected}) => showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (sheetContext) {
        final p = sheetContext.palette;
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(space(5), space(4), space(5), space(2)),
                child: Text('تغییر وضعیت چک', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(space(5), space(1), space(5), space(6)),
                child: Column(
                  spacing: space(1),
                  children: [
                    for (final status in CHECK_STATUSES)
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        checked: selected == status,
                        child: GestureDetector(
                          key: ValueKey('check-status-$status'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(sheetContext).pop(status),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 52),
                            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: 14),
                            decoration: BoxDecoration(
                              color: selected == status ? p.surfaceContainerHigh : null,
                              borderRadius: BorderRadius.circular(Radii.r3x),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration:
                                      BoxDecoration(shape: BoxShape.circle, color: p.checkBadge('$status-fg')),
                                ),
                                SizedBox(width: space(3)),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    spacing: 2,
                                    children: [
                                      Text(
                                        CHECK_STATUS_MAPPER[status]!,
                                        style: PoolatoTypography.bodyMedium.copyWith(
                                          fontWeight: selected == status ? FontWeight.w700 : null,
                                          color: p.onSurface,
                                        ),
                                      ),
                                      Text(
                                        CHECK_STATUS_HINTS[status]!,
                                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
