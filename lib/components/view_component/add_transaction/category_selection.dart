// Port of components/view-component/add-transaction/category-selection.component.vue:
// a page listing the categories of a type, each expandable (only by its
// "(n زیر مجموعه)" arrow) to its sub categories, with a search (500ms
// debounce). Used by settings (default categories) and add-budget
// ([hasAllSelect] adds "همه‌ی دسته‌بندی‌ها").
// Vue quirks kept: the sub count uses Latin digits; a search keeps a
// category whose name matches but drops its subs that don't.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../router/config/route_names.dart';
import '../../../stores/category/category_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/js_array.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_expansion.dart';
import '../../common/base/base_icon.dart';
import '../../common/base/base_text_input.dart';
import 'selection_header.dart';

/// The "all categories" pick of add-budget.
const Map<String, dynamic> allCategoriesItem = {'id': 'all', 'name': 'همه دسته‌بندی‌ها', 'type': 'expense'};

/// Opens the page in a 95% sheet (settings); completes with the pick.
/// "مدیریت دسته‌بندی‌ها" (and the empty state's button) closes it and opens
/// the category list.
Future<Map<String, dynamic>?> showCategorySelection(
  BuildContext context, {
  required String categoryType,
  bool hasBack = false,
  bool hasAllSelect = false,
}) async {
  final router = GoRouter.maybeOf(context);
  var manage = false;
  final picked = await showPoolatoSheet<Map<String, dynamic>>(
    context,
    size: const SheetSize.percent(95),
    builder: (sheetContext) => CategorySelection(
      categoryType: categoryType,
      hasBack: hasBack,
      hasAllSelect: hasAllSelect,
      onBack: () => Navigator.of(sheetContext).pop(),
      onSelect: (item) => Navigator.of(sheetContext).pop(item),
      onManage: () {
        manage = true;
        Navigator.of(sheetContext).pop();
      },
    ),
  );
  if (manage) router?.pushNamed(RouteNames.categories);
  return picked;
}

class CategorySelection extends ConsumerStatefulWidget {
  const CategorySelection({
    super.key,
    this.type,
    this.categoryType,
    this.hasBack = true,
    this.hasAllSelect = false,
    required this.onBack,
    required this.onSelect,
    required this.onManage,
  });

  final String? type;
  final String? categoryType;
  final bool hasBack;
  final bool hasAllSelect;
  final VoidCallback onBack;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback onManage;

  @override
  ConsumerState<CategorySelection> createState() => _CategorySelectionState();
}

class _CategorySelectionState extends ConsumerState<CategorySelection> {
  String _searchTerm = '';
  // the debounced query; null = no search ran yet
  String? _query;
  Timer? _debounce;
  final Set<Object?> _expanded = {};

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String value) {
    setState(() => _searchTerm = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _query = value);
    });
  }

  void _toggle(Object? id) => setState(() {
        if (!_expanded.remove(id)) _expanded.add(id);
      });

  List<Map<String, dynamic>> _subsOf(Map<String, dynamic> c) =>
      [for (final s in (c['subCategories'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = widget.type ?? widget.categoryType;
    final typed = jsSorted(
      ref.watch(categoryProvider).categoryTree.where((c) => c['type'] == type).toList(),
      compareByIndex,
    );

    var searched = typed;
    final query = _query;
    if (query != null) {
      searched = [
        for (final c in typed)
          if (_subsOf(c).isNotEmpty) {...c, 'subCategories': _subsOf(c).where((s) => '${s['name']}'.contains(query)).toList()}
          else c,
      ].where((c) => '${c['name']}'.contains(query) || _subsOf(c).any((s) => '${s['name']}'.contains(query))).toList();
    }

    final List<Widget> content;
    if (typed.isEmpty) {
      final style = TextStyle(color: p.textOnMain20, fontFamily: kFontFamily);
      content = [
        Padding(
          padding: EdgeInsets.symmetric(vertical: space(8)),
          child: Column(children: [
            Text('هیچ گونه دسته‌بندی ندارید!', style: style),
            Text('لطفا برای ادامه حداقل یک دسته‌بندی ایجاد کنید', style: style),
          ]),
        ),
        const Spacer(),
        Padding(
          padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
          child: BaseButton(isBlock: true, onPressed: widget.onManage, child: const Text('افزودن دسته‌بندی')),
        ),
      ];
    } else {
      content = [
        Expanded(
          child: ListView(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: space(8), vertical: space(4)),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: space(3), vertical: space(1)),
                  decoration: BoxDecoration(
                    border: Border.all(color: p.border10),
                    borderRadius: BorderRadius.circular(space(4)),
                  ),
                  child: BaseTextInput(
                    key: const ValueKey('selection-search'),
                    placeholder: 'جستجو',
                    prependIcon: 'search',
                    value: _searchTerm,
                    onChanged: _onSearch,
                  ),
                ),
              ),
              if (widget.hasAllSelect)
                Padding(
                  padding: EdgeInsets.only(bottom: space(4)),
                  child: GestureDetector(
                    key: const ValueKey('selection-all'),
                    onTap: () => widget.onSelect(allCategoriesItem),
                    child: Container(
                      color: p.surfaceContainer,
                      padding: EdgeInsets.symmetric(horizontal: space(4), vertical: space(3)),
                      child: Text('همه‌ی دسته‌بندی‌ها',
                          style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                    ),
                  ),
                ),
              for (final category in searched) ...[
                _category(p, category),
                SizedBox(height: space(2)),
              ],
            ],
          ),
        ),
      ];
    }

    return ColoredBox(
      color: p.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionHeader(
            manageLabel: 'مدیریت دسته‌بندی‌ها',
            onManage: widget.onManage,
            onBack: widget.onBack,
            hasBack: widget.hasBack,
          ),
          ...content,
        ],
      ),
    );
  }

  Widget _category(PoolatoColors p, Map<String, dynamic> category) {
    final subs = _subsOf(category);
    final expanded = _expanded.contains(category['id']);
    return BaseExpansion(
      key: ValueKey('selection-category-${category['id']}'),
      expanded: expanded,
      defaultExpansion: false,
      header: Container(
        color: p.surfaceContainer,
        padding: EdgeInsets.symmetric(horizontal: space(6), vertical: space(3)),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                key: ValueKey('selection-item-${category['id']}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onSelect(category),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon('${category['color']}')),
                      child: BaseIcon('${category['icon']}', size: 20, color: p.textOnMinor10),
                    ),
                    SizedBox(width: space(2)),
                    Expanded(
                      child: Text(
                        '${category['name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: space(8)),
            GestureDetector(
              key: ValueKey('selection-toggle-${category['id']}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _toggle(category['id']),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (subs.isNotEmpty) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 66),
                      child: Text(
                        '(${subs.length} زیر مجموعه)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 10, color: p.textOnMain40),
                      ),
                    ),
                    SizedBox(width: space(1.5)),
                    AnimatedRotation(
                      duration: const Duration(milliseconds: 300),
                      curve: const Cubic(0.25, 0.1, 0.25, 1.0),
                      turns: expanded ? -0.25 : 0.25,
                      child: const BaseIcon('arrow-right', size: 16, color: Color(0xFF999999)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      contentBelow: Container(
        color: p.surfaceContainer,
        padding: EdgeInsets.fromLTRB(space(5), space(2), space(5), space(3)),
        child: Column(
          children: [
            for (final sub in subs) ...[
              if (sub != subs.first) SizedBox(height: space(1.5)),
              GestureDetector(
                key: ValueKey('selection-item-${sub['id']}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onSelect(sub),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: space(4)),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(space(2))),
                        child: BaseIcon('${sub['icon']}', size: 16, color: Colors.white),
                      ),
                      SizedBox(width: space(3)),
                      Text('${sub['name']}', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
