// Port of components/view-component/tools/loan/repeat-unit-bottom-sheet.vue:
// the unit a loan repeats in (day, week, month, year), each with an example
// worked out from the first installment's date. Picked here, handed back on
// تأیید.
import 'package:flutter/material.dart';

import '../../../../constants/loan.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';

Future<Map<String, dynamic>?> showRepeatUnitBottomSheet(
  BuildContext context, {
  String selected = 'month',
  Object? every = 1,
  String firstPayDate = '',
}) =>
    showPoolatoSheet<Map<String, dynamic>>(
      context,
      mutedHandle: true,
      builder: (_) => RepeatUnitBottomSheet(selected: selected, every: every, firstPayDate: firstPayDate),
    );

class RepeatUnitBottomSheet extends StatefulWidget {
  const RepeatUnitBottomSheet({super.key, this.selected = 'month', this.every = 1, this.firstPayDate = ''});

  /// the selected unit's value: 'day' | 'week' | 'month' | 'year'
  final String selected;
  final Object? every;

  /// the first installment's date, which the examples are worked out from
  final String firstPayDate;

  @override
  State<RepeatUnitBottomSheet> createState() => _RepeatUnitBottomSheetState();
}

class _RepeatUnitBottomSheetState extends State<RepeatUnitBottomSheet> {
  // picked here, handed over only on تأیید
  late String _chosen = widget.selected;

  Map<String, String> get _examples {
    // "دوشنبه 10 آذر 1404" → ['دوشنبه', '10', 'آذر', '1404']
    final parts = widget.firstPayDate.isNotEmpty ? formatJalaaliFullDate(widget.firstPayDate).split(' ') : <String>[];
    final weekday = parts.isNotEmpty ? parts[0] : null;
    final day = parts.length > 1 ? parts[1] : null;
    final month = parts.length > 2 ? parts[2] : 'undefined';
    return {
      'day': 'مثلا هر ۱۰ روز یک بار',
      'week': weekday != null ? 'در روز $weekday، مثل موعد اولین قسط' : 'در همان روز هفته‌ی اولین قسط',
      'month': day != null ? 'روز $day هر ماه · هر ۳ ماه، هر ۶ ماه و…' : 'هر ماه، هر ۳ ماه، هر ۶ ماه و…',
      'year': day != null ? 'هر سال $day $month' : 'هر سال در روز اولین قسط',
    };
  }

  void _confirm() {
    final period = PAYMENT_PERIODS.firstWhere((p) => p['value'] == _chosen, orElse: () => PAYMENT_PERIODS[2]);
    Navigator.of(context).pop(<String, dynamic>{...period});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final examples = _examples;
    return Padding(
      padding: EdgeInsets.fromLTRB(space(5), space(4), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('تکرار هر ${widget.every} …', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(2)),
          Text(
            'عدد را در فرم بنویسید و واحد را اینجا انتخاب کنید. روز تکرار از موعد اولین قسط گرفته می‌شود.',
            style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
          ),
          SizedBox(height: space(1) + space(2)),
          Semantics(
            label: 'واحد تکرار',
            child: Column(
              children: [
                for (final period in PAYMENT_PERIODS)
                  () {
                    final value = '${period['value']}';
                    final selected = value == _chosen;
                    return Semantics(
                      inMutuallyExclusiveGroup: true,
                      checked: selected,
                      child: GestureDetector(
                        key: ValueKey('repeat-unit-$value'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _chosen = value),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(1)),
                          decoration:
                              BoxDecoration(border: Border(bottom: BorderSide(color: p['surface-outline-variant']))),
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected ? p.primary : p.onSurfaceVariant,
                                    width: selected ? 6 : 2,
                                  ),
                                ),
                              ),
                              SizedBox(width: space(3)),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${period['name']}',
                                        style: PoolatoTypography.vLabelLarge.copyWith(
                                            fontWeight: selected ? FontWeight.w700 : null, color: p.onSurface)),
                                    Text(examples[value] ?? '',
                                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
          SizedBox(height: space(2) + space(2)),
          BaseButton(key: const ValueKey('repeat-unit-confirm'), isBlock: true, onPressed: _confirm, child: const Text('تأیید')),
        ],
      ),
    );
  }
}
