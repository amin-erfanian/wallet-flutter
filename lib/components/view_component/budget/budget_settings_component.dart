// Port of components/view-component/budget/budget-settings.component.vue
// (2.0 restyle, content-sized sheet): the period type (monthly only, shown
// checked) and its first day; ثبت completes with the new period type
// (update:settings).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_icon.dart';
import '../../common/custom_picker.dart';
import '../transactions/filter/transaction_filters_component.dart' show startDayOptions;

Future<Map<String, dynamic>?> showBudgetSettings(BuildContext context, {required Map<String, dynamic> filter}) =>
    showPoolatoSheet<Map<String, dynamic>>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => BudgetSettings(filter: filter),
    );

class BudgetSettings extends StatefulWidget {
  const BudgetSettings({super.key, required this.filter});

  final Map<String, dynamic> filter;

  @override
  State<BudgetSettings> createState() => _BudgetSettingsState();
}

class _BudgetSettingsState extends State<BudgetSettings> {
  late Map<String, dynamic> _periodType = Map<String, dynamic>.from(widget.filter['periodType'] as Map);

  static const List<Map<String, String>> _periodTypes = [
    {'key': 'monthly', 'title': 'ماهانه'},
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final options = startDayOptions('monthly');
    // the picker shows the filter's start day (its model-value), not the draft
    final startDay = (widget.filter['periodType'] as Map?)?['startDay'];
    PickerItem<int>? selected;
    for (final o in options) {
      if (startDay is Map && o.value == startDay['value']) selected = o;
    }
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);

    Widget field(String title, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: EdgeInsets.symmetric(horizontal: space(1)), child: Text(title, style: label)),
            SizedBox(height: space(1.5)),
            child,
          ],
        );

    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('تنظیمات بودجه‌بندی', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(4)),
          field(
            'نوع بازه زمانی',
            Column(
              children: [
                for (final type in _periodTypes)
                  // like the settle sheet's options
                  Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: type['key'] == 'monthly',
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
                      decoration: BoxDecoration(
                        color: type['key'] == 'monthly' ? p['success-container'] : null,
                        border: Border.all(
                            color: type['key'] == 'monthly' ? p.success : p['surface-outline-variant']),
                        borderRadius: BorderRadius.circular(Radii.r3x),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              type['title']!,
                              style: PoolatoTypography.bodyMedium.copyWith(
                                color: p.onSurface,
                                fontWeight: type['key'] == 'monthly' ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (type['key'] == 'monthly') ...[
                            SizedBox(width: space(2.5)),
                            BaseIcon('tick', size: 20, color: p['on-success-container']),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          field(
            'اولین روز بازه زمانی',
            Container(
              padding: EdgeInsets.symmetric(horizontal: space(4)),
              decoration: BoxDecoration(
                color: p['surface-container-lowest'],
                borderRadius: BorderRadius.circular(Radii.r3x),
              ),
              child: CustomPicker<int>(
                label: 'شروع در:',
                items: options,
                value: selected,
                onChanged: (item) => setState(() => _periodType = {
                      ..._periodType,
                      'startDay': {'label': item.label, 'value': item.value},
                    }),
              ),
            ),
          ),
          SizedBox(height: space(4)),
          BaseButton(
            key: const ValueKey('budget-settings-submit'),
            isBlock: true,
            onPressed: () => Navigator.of(context).pop(_periodType),
            child: const Text('ثبت'),
          ),
        ],
      ),
    );
  }
}
