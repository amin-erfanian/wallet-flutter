// Port of components/shared/month-bottom-sheet.component.vue.
// A 3-column grid of the months; picking one closes the sheet with its
// zero-based index (the Vue `select:month` event).
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_bottom_sheet.dart';

/// Opens the sheet; completes with the picked month (zero-based), or null.
Future<int?> showMonthBottomSheet(
  BuildContext context, {
  required List<String> months,
  int? selectedMonth,
}) {
  return showPoolatoSheet<int>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => MonthBottomSheet(months: months, selectedMonth: selectedMonth),
  );
}

class MonthBottomSheet extends StatelessWidget {
  const MonthBottomSheet({super.key, required this.months, this.selectedMonth});

  final List<String> months;

  /// Zero-based index into [months].
  final int? selectedMonth;

  @override
  Widget build(BuildContext context) {
    return PeriodSheetBody(
      title: 'انتخاب ماه',
      children: [
        for (var index = 0; index < months.length; index++)
          PeriodSheetItem(
            key: ValueKey('month-$index'),
            label: months[index],
            isSelected: index == selectedMonth,
            onTap: () => Navigator.of(context).pop(index),
          ),
      ],
    );
  }
}

/// The layout the month and year sheets share: padding 24/20/32, the title,
/// then a 3-column grid with 12px gaps.
class PeriodSheetBody extends StatelessWidget {
  const PeriodSheetBody({
    super.key,
    required this.title,
    required this.children,
    this.listMaxHeight,
    this.listController,
  });

  final String title;
  final List<Widget> children;

  /// When set, the grid scrolls inside this height.
  final double? listMaxHeight;
  final ScrollController? listController;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // grid-template-columns: repeat(3, 1fr); gap: space(3); 48px rows
    Widget grid = GridView.builder(
      controller: listController,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: listMaxHeight == null ? const NeverScrollableScrollPhysics() : null,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: space(3),
        crossAxisSpacing: space(3),
        mainAxisExtent: 48,
      ),
      itemCount: children.length,
      itemBuilder: (_, i) => children[i],
    );
    if (listMaxHeight != null) {
      grid = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: listMaxHeight!),
        // @include hide-scrollbar()
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: grid,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: PoolatoTypography.vTitleMedium.copyWith(
              letterSpacing: -0.004 * 16,
              color: p.onSurface,
            ),
          ),
          SizedBox(height: space(6)),
          Flexible(child: grid),
        ],
      ),
    );
  }
}

/// A month / year button: 48px high, outlined, primary-container when selected.
class PeriodSheetItem extends StatelessWidget {
  const PeriodSheetItem({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: const Cubic(0.25, 0.1, 0.25, 1.0), // CSS ease
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? p['primary-container'] : null,
          border: Border.all(color: isSelected ? p.primary : p['surface-outline-variant']),
          borderRadius: BorderRadius.circular(Radii.r3x),
        ),
        child: Text(
          label,
          style: PoolatoTypography.vBodyMedium.copyWith(color: p.onSurface),
        ),
      ),
    );
  }
}
