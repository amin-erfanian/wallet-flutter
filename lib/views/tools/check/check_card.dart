// Port of views/tools/check/check-card.vue: the checks page's card. The bank,
// the serial number, the amount in the type's colour and the status; two
// counterparties and how many more; the description; the type and the due
// date. An unsettled check past its date has a red outline.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/general/flip_reorder.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/check.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/bank_logo_utilities.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/rec.dart';
import 'check_status_sheet.dart';

const int _maxShownContacts = 2;

Rec? checkBankOf(Rec check) {
  final bank = check['bank'];
  return bank is Map ? Map<String, dynamic>.from(bank) : null;
}

/// The check's amount in the main currency, formatted.
String checkAmountInMain(MainCurrency main, Rec check) {
  final amount = jsNumber(removeCommas(check['amount']));
  return formatNumberWithCommas(jsNum(main.convertToMainCurrency(amount.isNaN ? 0 : amount, check['currency'])));
}

/// A counterparty's chip, on the card and on the check's page.
class CheckContactChip extends StatelessWidget {
  const CheckContactChip({super.key, required this.text, this.hasIcon = true});

  final String text;
  final bool hasIcon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 24,
      padding: EdgeInsets.symmetric(horizontal: space(2)),
      decoration: BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasIcon) ...[
            BaseIcon('user.outline', size: 12, color: p.onSurfaceVariant),
            SizedBox(width: space(1)),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class CheckCard extends ConsumerWidget {
  const CheckCard({
    super.key,
    required this.check,
    required this.onOpen,
    this.showDragHandle = false,
    this.dragHandle,
  });

  final Rec check;
  final VoidCallback onOpen;
  final bool showDragHandle;
  final Widget Function(Widget handle)? dragHandle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final bank = checkBankOf(check);
    final logo = getBankLogoIcon(bank);
    final contacts = check['contacts'] as List? ?? const [];
    // only an unsettled check is late
    final isOverdue = const ['in_progress', 'deposited'].contains(check['status']) &&
        jalaaliDateKey(check['due']) < jalaaliDateKey(getCurrentJalaaliDateTime());
    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);

    return GestureDetector(
      key: ValueKey('check-${check['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(Radii.r4x),
          border: Border.all(color: isOverdue ? p.error.withValues(alpha: 0.35) : Colors.transparent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CardDragHandle(shown: showDragHandle, wrap: dragHandle),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p['bank-icon-background']),
                  child: logo.isEmpty ? null : BaseIcon(logo, size: 26),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        jsTruthy(bank?['nameFA']) ? '${bank!['nameFA']}' : 'چک',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface),
                      ),
                      if (jsTruthy(check['idNumber']))
                        Text('${check['idNumber']}',
                            maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: muted),
                    ],
                  ),
                ),
                SizedBox(width: space(3)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: space(1),
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: checkAmountInMain(main, check)),
                        TextSpan(
                          text: ' ${main.mainCurrency?['name'] ?? ''}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                        ),
                      ]),
                      softWrap: false,
                      style: PoolatoTypography.bodyMedium
                          .copyWith(fontWeight: FontWeight.w700, color: p.checkBadge('${check['type']}-fg')),
                    ),
                    CheckBadge(
                      colorKey: '${check['status']}',
                      text: CHECK_STATUS_MAPPER[check['status']] ?? '',
                    ),
                  ],
                ),
              ],
            ),
            // the counterparties: two, then how many more
            if (contacts.isNotEmpty) ...[
              SizedBox(height: space(2.5)),
              Row(
                spacing: space(1.5),
                children: [
                  for (final contact in contacts.take(_maxShownContacts))
                    Flexible(child: CheckContactChip(text: '${(contact as Map)['name'] ?? ''}')),
                  if (contacts.length > _maxShownContacts)
                    CheckContactChip(text: '+${contacts.length - _maxShownContacts}', hasIcon: false),
                ],
              ),
            ],
            if (jsTruthy(check['description'])) ...[
              SizedBox(height: space(2.5)),
              Text('${check['description']}',
                  maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: muted),
            ],
            SizedBox(height: space(2.5)),
            Container(
              padding: EdgeInsets.only(top: space(2.5)),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p['surface-outline-variant']))),
              child: Row(
                children: [
                  CheckBadge(colorKey: '${check['type']}', text: checkTypeLabel(check['type'])),
                  const Spacer(),
                  BaseIcon('calendar.outline', size: 14, color: isOverdue ? p.error : p.onSurfaceVariant),
                  SizedBox(width: space(1)),
                  Text(
                    formatJalaaliFullDate('${check['due']}', showDayName: false),
                    style: isOverdue ? muted.copyWith(color: p.error, fontWeight: FontWeight.w500) : muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
