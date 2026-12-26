// Port of components/shared/category-bottom-sheet.component.vue: the
// categories of a type, searchable, each with its subs behind a toggle.
// Completes with the picked category; the pen (and the empty state's
// button) closes it and opens the category list instead.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../router/config/route_names.dart';
import '../../stores/category/category_notifier.dart';
import '../../theme/palette_tokens.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/js_array.dart';
import '../../utilities/persian_digits.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input_new.dart';
import 'selectable_tile.dart';

/// What the sheet closed with: a category, or a request to manage them.
sealed class CategorySheetResult {}

class CategoryPicked extends CategorySheetResult {
  CategoryPicked(this.category);
  final Map<String, dynamic> category;
}

class ManageCategories extends CategorySheetResult {}

/// Opens the sheet. Managing categories closes it and opens the category
/// list ([onManage] runs first, e.g. to close the form it was opened from).
Future<Map<String, dynamic>?> showCategoryBottomSheet(
  BuildContext context, {
  required String? type,
  Map<String, dynamic>? selectedCategory,
  String title = 'دسته‌بندی',
  VoidCallback? onManage,
  bool hasAllOption = false,
}) async {
  final router = GoRouter.maybeOf(context);
  final result = await showPoolatoSheet<CategorySheetResult>(
    context,
    size: const SheetSize.percent(95),
    mutedHandle: true,
    builder: (_) => CategoryBottomSheet(
      type: type,
      selectedCategory: selectedCategory,
      title: title,
      hasAllOption: hasAllOption,
    ),
  );
  if (result is ManageCategories) {
    onManage?.call();
    router?.pushNamed(RouteNames.categories);
    return null;
  }
  return result is CategoryPicked ? result.category : null;
}

class CategoryBottomSheet extends ConsumerStatefulWidget {
  const CategoryBottomSheet({
    super.key,
    required this.type,
    this.selectedCategory,
    this.title = 'دسته‌بندی',
    this.hasAllOption = false,
  });

  /// 'expense' or 'income'
  final String? type;
  final Map<String, dynamic>? selectedCategory;
  final String title;

  /// an "all categories" choice above the rest (budgets)
  final bool hasAllOption;

  @override
  ConsumerState<CategoryBottomSheet> createState() => _CategoryBottomSheetState();
}

class _CategoryBottomSheetState extends ConsumerState<CategoryBottomSheet> {
  String _searchTerm = '';
  final Set<Object?> _openCategoryIds = {};

  String get _query => _searchTerm.trim();

  // while searching, every category with matching subs is shown open
  bool _isOpen(Map<String, dynamic> category) => _query.isNotEmpty || _openCategoryIds.contains(category['id']);

  void _toggle(Map<String, dynamic> category) => setState(() {
        if (!_openCategoryIds.remove(category['id'])) _openCategoryIds.add(category['id']);
      });

  bool _isSelected(Map<String, dynamic> category) =>
      widget.selectedCategory != null && widget.selectedCategory!['id'] == category['id'];

  void _select(Map<String, dynamic> category) => Navigator.of(context).pop(CategoryPicked(category));

  void _manage() => Navigator.of(context).pop(ManageCategories());

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final typed = jsSorted(
      ref.watch(categoryProvider).categoryTree.where((c) => c['type'] == widget.type).toList(),
      compareByIndex,
    );

    // A matching category keeps all its subs; otherwise only matching subs
    // (and the category above them) are shown
    final searched = <({Map<String, dynamic> category, List<Map<String, dynamic>> subs})>[];
    for (final category in typed) {
      final subCategories = [
        for (final s in (category['subCategories'] as List? ?? const [])) Map<String, dynamic>.from(s as Map),
      ];
      final isMatch = '${category['name']}'.contains(_query);
      final subs = isMatch ? subCategories : subCategories.where((s) => '${s['name']}'.contains(_query)).toList();
      if (!isMatch && subs.isEmpty) continue;
      searched.add((category: category, subs: subs));
    }

    final emptyStyle = PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: SheetTitle(widget.title)),
              SizedBox(width: space(6)),
              Semantics(
                button: true,
                label: 'مدیریت دسته‌بندی‌ها',
                child: GestureDetector(
                  key: const ValueKey('manage-categories'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _manage,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(child: BaseIcon('pen-2.outline', size: 20, color: p.primaryShade)),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: space(2) + space(4)),
          if (typed.isNotEmpty) ...[
            BaseTextInputNew(
              name: 'category-search',
              placeholder: 'جستجو در دسته‌بندی‌ها',
              prependIcon: 'search.outline',
              clearable: true,
              value: _searchTerm,
              onChanged: (v) => setState(() => _searchTerm = v),
            ),
            SizedBox(height: space(4)),
            // every category at once, e.g. a budget for all spending
            if (widget.hasAllOption && _query.isEmpty) ...[
              _allTile(p),
              SizedBox(height: space(3)),
            ],
            for (final item in searched) ...[
              _categoryTile(p, item.category, item.subs),
              SizedBox(height: space(3)),
            ],
            if (searched.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: space(6)),
                child: Text('دسته‌بندی‌ای پیدا نشد', textAlign: TextAlign.center, style: emptyStyle),
              ),
          ] else ...[
            Padding(
              padding: EdgeInsets.symmetric(vertical: space(6)),
              child: Column(
                children: [
                  Text('هیچ گونه دسته‌بندی ندارید!', textAlign: TextAlign.center, style: emptyStyle),
                  Text('لطفا برای ادامه حداقل یک دسته‌بندی ایجاد کنید', textAlign: TextAlign.center, style: emptyStyle),
                ],
              ),
            ),
            SizedBox(height: space(4)),
            BaseButton(isBlock: true, onPressed: _manage, child: const Text('افزودن دسته‌بندی')),
          ],
        ],
      ),
    );
  }

  // the same choice the old category page made for budgets
  Map<String, dynamic> get _allCategories => {
        'id': 'all',
        'name': 'همه دسته‌بندی‌ها',
        'type': widget.type ?? 'expense',
      };

  Widget _allTile(PoolatoColors p) {
    final all = _allCategories;
    return SelectableTile(
      key: const ValueKey('category-all'),
      selected: _isSelected(all),
      padding: EdgeInsets.symmetric(vertical: space(3)),
      child: GestureDetector(
        key: const ValueKey('category-pick-all'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(all),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: space(3)),
          child: Row(
            children: [
              BaseIcon('category', size: 20, color: p.onSurface),
              SizedBox(width: space(2)),
              Flexible(
                child: Text(
                  '${all['name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryTile(PoolatoColors p, Map<String, dynamic> category, List<Map<String, dynamic>> subs) {
    final open = subs.isNotEmpty && _isOpen(category);
    return SelectableTile(
      key: ValueKey('category-${category['id']}'),
      selected: _isSelected(category),
      padding: EdgeInsets.symmetric(vertical: space(3)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(3)),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      key: ValueKey('category-pick-${category['id']}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _select(category),
                      child: Row(
                        children: [
                          BaseIcon('${category['icon']}',
                              size: 20, color: iconColors['${category['color']}'] ?? p.onSurface),
                          SizedBox(width: space(2)),
                          Flexible(
                            child: Text(
                              '${category['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (subs.isNotEmpty) ...[
                    SizedBox(width: space(2)),
                    Container(width: 1, color: p['surface-outline-variant']),
                    SizedBox(width: space(2)),
                    GestureDetector(
                      key: ValueKey('category-toggle-${category['id']}'),
                      onTap: () => _toggle(category),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: space(2), vertical: 2),
                        decoration: BoxDecoration(
                          color: p.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(360),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(toPersianDigits(subs.length),
                                style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurface)),
                            SizedBox(width: space(1)),
                            BaseIcon('alt-arrow-down.outline',
                                size: 16, color: open ? p.onSurface : p.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (open) ...[
            SizedBox(height: space(3)),
            Container(height: 1, color: p['surface-outline-variant']),
            SizedBox(height: space(3)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space(3)),
              child: Wrap(
                spacing: space(2),
                runSpacing: space(2),
                children: [for (final sub in subs) _subTile(p, sub)],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _subTile(PoolatoColors p, Map<String, dynamic> sub) {
    final selected = _isSelected(sub);
    return GestureDetector(
      key: ValueKey('category-pick-${sub['id']}'),
      onTap: () => _select(sub),
      child: Container(
        constraints: const BoxConstraints(minHeight: 28, minWidth: 48),
        padding: EdgeInsets.symmetric(horizontal: space(2), vertical: 6),
        decoration: BoxDecoration(
          color: selected ? p['primary-container'] : p.surfaceContainerHigh,
          border: Border.all(color: selected ? p.primary : Colors.transparent),
          borderRadius: BorderRadius.circular(Radii.r2x),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BaseIcon('${sub['icon']}', size: 16, color: p.onSurfaceVariant),
            SizedBox(width: space(1)),
            Text('${sub['name']}', style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurface)),
          ],
        ),
      ),
    );
  }
}
