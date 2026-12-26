// Port of components/view-component/budget/budget-source-sheet.vue (2.0): a
// budget's source, every transaction in one currency. Picked here, applied by
// the button (completes with the currency); closing it any other way leaves
// it as it was. Without wallets it offers to add one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../stores/resource/resource_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../views/add_resource/add_resource_view.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_toggle.dart';

Future<String?> showBudgetSourceSheet(BuildContext context, {required Object? currency}) =>
    showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => BudgetSourceSheet(currency: currency),
    );

class BudgetSourceSheet extends ConsumerStatefulWidget {
  const BudgetSourceSheet({super.key, required this.currency});

  /// the budget's currency, set only when applied
  final Object? currency;

  @override
  ConsumerState<BudgetSourceSheet> createState() => _BudgetSourceSheetState();
}

class _BudgetSourceSheetState extends ConsumerState<BudgetSourceSheet> {
  // the choice while the sheet is open
  late Object? _draft = widget.currency;

  void _apply() => Navigator.of(context).pop('$_draft');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groups = ref.watch(currencyGroupsProvider);
    final small = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(3), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('منبع بودجه', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(4)),
          if (groups.isNotEmpty) ...[
            for (var i = 0; i < groups.length; i++) ...[
              if (i > 0) SizedBox(height: space(2)),
              _option(p, groups[i].currency),
            ],
            SizedBox(height: space(4)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space(1)),
              child: Text('بودجه‌بندی تمامی تراکنش‌های ${_draft ?? ''}ی را شامل خواهد شد.', style: small),
            ),
            SizedBox(height: space(4)),
            BaseButton(
              key: const ValueKey('budget-source-apply'),
              isBlock: true,
              disabled: _draft == null || '$_draft'.isEmpty,
              onPressed: _apply,
              child: const Text('اعمال'),
            ),
          ] else ...[
            Padding(
              padding: EdgeInsets.symmetric(vertical: space(6)),
              child: Column(
                children: [
                  Text('هیچ کیف پولی نداری',
                      textAlign: TextAlign.center, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                  SizedBox(height: space(1)),
                  Text('برای ادامه حداقل یک کیف پول بساز.', textAlign: TextAlign.center, style: small),
                ],
              ),
            ),
            SizedBox(height: space(4)),
            BaseButton(
              isBlock: true,
              onPressed: () => showAddResourceFlow(context, ref),
              child: const Text('افزودن کیف پول'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _option(PoolatoColors p, Object? currency) {
    final checked = _draft == currency;
    return GestureDetector(
      key: ValueKey('budget-source-$currency'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _draft = currency),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
        constraints: const BoxConstraints(minHeight: 52),
        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
        decoration: BoxDecoration(
          color: checked ? p['primary-container'] : Colors.transparent,
          border: Border.all(color: checked ? p.primary : p['surface-outline-variant']),
          borderRadius: BorderRadius.circular(Radii.r3x),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'همه‌ی تراکنش‌های $currencyی',
                style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
              ),
            ),
            SizedBox(width: space(3)),
            BaseToggle(checked: checked, onChanged: (_) => setState(() => _draft = currency)),
          ],
        ),
      ),
    );
  }
}
