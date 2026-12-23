// Port of components/view-component/add-transaction/multi-resource-selection.component.vue:
// the budget's source. One toggle per currency of the wallets ("همه‌ی
// تراکنش‌های تومانی"); the budget counts every transaction in that currency.
// Without wallets: add one. The commented-out per-wallet mode is not ported.
// Shown as a 95% sheet (the Vue page slid in over the budget sheet), like the
// other selection pages; completes with the picked currency.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../stores/resource/resource_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../views/add_resource/add_resource_view.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_icon.dart';
import '../../common/base/base_toggle.dart';

Future<String?> showMultiResourceSelection(BuildContext context, {required String? currency, bool hasBack = true}) =>
    showPoolatoSheet<String>(
      context,
      size: const SheetSize.percent(95),
      builder: (sheetContext) => MultiResourceSelection(currency: currency, hasBack: hasBack),
    );

class MultiResourceSelection extends ConsumerStatefulWidget {
  const MultiResourceSelection({super.key, required this.currency, this.hasBack = true});

  final String? currency;
  final bool hasBack;

  @override
  ConsumerState<MultiResourceSelection> createState() => _MultiResourceSelectionState();
}

class _MultiResourceSelectionState extends ConsumerState<MultiResourceSelection> {
  late String? _currency = widget.currency;

  // Select all resources for chosen currency
  void _toggleCurrencyGroup(String currency) {
    if (_currency == currency) return;
    setState(() => _currency = currency);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groups = ref.watch(currencyGroupsProvider);
    const white = Color(0xFFFFFFFF);
    return ColoredBox(
      color: p.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: p.secondary,
            padding: EdgeInsets.all(space(5)),
            child: Row(
              children: [
                Expanded(
                  child: Text('انتخاب منبع بودجه', style: PoolatoTypography.labelMedium.copyWith(color: white)),
                ),
                GestureDetector(
                  key: const ValueKey('budget-source-back'),
                  // change:page('main'): back with the pick
                  onTap: () => Navigator.of(context).pop(_currency),
                  child: BaseIcon(widget.hasBack ? 'arrow-left' : 'close-circle', size: 26, color: white),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
              children: groups.isNotEmpty
                  ? [
                      for (final group in groups) ...[
                        GestureDetector(
                          key: ValueKey('budget-source-${group.currency}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _toggleCurrencyGroup('${group.currency}'),
                          child: Container(
                            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
                            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('همه‌ی تراکنش‌های ${group.currency}ی',
                                      style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                                ),
                                BaseToggle(
                                  checked: _currency == group.currency,
                                  onChanged: (_) => _toggleCurrencyGroup('${group.currency}'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: space(3)),
                      ],
                      Text(
                        'بودجه‌بندی تمامی تراکنش‌های $_currencyی را شامل خواهد شد.',
                        style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
                      ),
                    ]
                  : [
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: space(8)),
                        child: Column(
                          children: [
                            Text('هیچ کیف پولی ندارید!', style: TextStyle(fontFamily: kFontFamily, color: p.textOnMain20)),
                            Text('لطفا برای ادامه حداقل یک کیف پول ایجاد کنید',
                                style: TextStyle(fontFamily: kFontFamily, color: p.textOnMain20)),
                          ],
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(0, space(2), 0, space(8)),
                        child: BaseButton(
                          isBlock: true,
                          onPressed: () async {
                            final navigator = Navigator.of(context);
                            final added = await showAddResourceFlow(context, ref);
                            // modal:close
                            if (added && mounted) navigator.pop(_currency);
                          },
                          child: const Text('افزودن کیف پول'),
                        ),
                      ),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}
