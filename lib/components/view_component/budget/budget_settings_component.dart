// Port of components/view-component/budget/budget-settings.component.vue
// (95% sheet): the period type (monthly only, shown checked) and its first
// day; ثبت completes with the new period type (update:settings).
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
      size: const SheetSize.percent(95),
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const white = Color(0xFFFAFAFA);
    final options = startDayOptions('monthly');
    final startDay = _periodType['startDay'];
    PickerItem<int>? selected;
    for (final o in options) {
      if (startDay is Map && o.value == startDay['value']) selected = o;
    }

    Widget section(String title, Widget child) => Container(
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 18, fontWeight: FontWeight.w500, color: p.textOnMain10)),
              SizedBox(height: space(4)),
              Padding(padding: EdgeInsets.symmetric(vertical: space(4)), child: child),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: p.primary,
          padding: EdgeInsets.fromLTRB(space(6), space(6), space(6), space(3)),
          child: Row(
            children: [
              Expanded(child: Text('تنظیمات بودجه‌بندی', style: PoolatoTypography.bodyMedium.copyWith(color: white))),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: const SizedBox(width: 28, height: 28, child: Center(child: BaseIcon('close-circle', size: 24, color: white))),
              ),
            ],
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: p.surface,
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space(8), horizontal: space(4)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        section(
                          'نوع بازه زمانی',
                          Container(
                            padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
                            decoration: BoxDecoration(color: p.secondary, borderRadius: BorderRadius.circular(space(2))),
                            child: const Row(
                              children: [
                                Expanded(child: Text('ماهانه', style: TextStyle(fontFamily: kFontFamily, height: 2, color: white))),
                                SizedBox(
                                  width: 26,
                                  child: Text('✓', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: white)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: space(4)),
                        section(
                          'اولین روز بازه زمانی',
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: space(4)),
                            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(space(3))),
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
                        const Spacer(),
                        BaseButton(
                          key: const ValueKey('budget-settings-submit'),
                          isBlock: true,
                          onPressed: () => Navigator.of(context).pop(_periodType),
                          child: const Text('ثبت'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
