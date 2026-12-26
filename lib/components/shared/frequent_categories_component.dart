// Port of components/shared/frequent-categories.component.vue: the most used
// categories of a type as chips under the category field. It starts in line
// with the form's fields but scrolls edge to edge (pulled out over the
// parent's [inset] padding, which the list puts back as its own).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stores/category/category_notifier.dart';
import '../../theme/palette_tokens.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

class FrequentCategories extends ConsumerStatefulWidget {
  const FrequentCategories({
    super.key,
    required this.type,
    required this.selectedCategory,
    required this.onSelect,
    this.inset = 16,
    this.hasAllOption = false,
  });

  /// 'expense' or 'income'
  final String type;
  final Map<String, dynamic>? selectedCategory;
  final ValueChanged<Map<String, dynamic>> onSelect;

  /// The horizontal padding of the form it's placed in.
  final double inset;

  /// an "all categories" badge first (budgets); the same choice as the
  /// category sheet's
  final bool hasAllOption;

  @override
  ConsumerState<FrequentCategories> createState() => _FrequentCategoriesState();
}

class _FrequentCategoriesState extends ConsumerState<FrequentCategories> {
  @override
  void initState() {
    super.initState();
    // the cached ones show right away, then they're brought up to date
    Future.microtask(() => ref.read(categoryProvider.notifier).refreshFrequentCategories());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(categoryProvider);
    final categories = [
      if (widget.hasAllOption)
        {'id': 'all', 'name': 'همه دسته‌بندی‌ها', 'type': widget.type, 'icon': 'category'},
      ...state.frequentCategories(widget.type),
    ];
    if (categories.isEmpty) return const SizedBox.shrink();
    final categoryMap = state.categoryMap;

    // a delegate, not a LayoutBuilder: the form measures its intrinsic height
    return CustomSingleChildLayout(
      delegate: _BleedDelegate(widget.inset),
      child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            itemCount: categories.length,
            separatorBuilder: (_, _) => SizedBox(width: space(2)),
            itemBuilder: (context, index) {
              final category = categories[index];
              final selected = widget.selectedCategory?['id'] == category['id'];
              // sub categories take their parent's color
              final colorName = category['parentId'] != null
                  ? (categoryMap['${category['parentId']}']?['color'])
                  : category['color'];
              return GestureDetector(
                key: ValueKey('frequent-category-${category['id']}'),
                onTap: () => widget.onSelect(category),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  constraints: const BoxConstraints(minWidth: 48),
                  padding: EdgeInsets.symmetric(horizontal: space(2)),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? p['primary-container'] : p.surfaceContainerHigh,
                    border: Border.all(color: selected ? p.primary : Colors.transparent),
                    borderRadius: BorderRadius.circular(Radii.r2x),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BaseIcon(
                        '${category['icon']}',
                        size: 16,
                        color: iconColors['$colorName'] ?? p.onSurface,
                      ),
                      SizedBox(width: space(1)),
                      Text(
                        '${category['name']}',
                        style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurface),
                      ),
                    ],
                  ),
                ),
              );
            },
      ),
    );
  }
}

/// 28px high, as wide as the parent plus [inset] on both sides.
class _BleedDelegate extends SingleChildLayoutDelegate {
  const _BleedDelegate(this.inset);
  final double inset;

  @override
  Size getSize(BoxConstraints constraints) => constraints.constrain(Size(constraints.maxWidth, 28));

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth + inset * 2, height: 28);

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(-inset, 0);

  @override
  bool shouldRelayout(_BleedDelegate oldDelegate) => oldDelegate.inset != inset;
}
