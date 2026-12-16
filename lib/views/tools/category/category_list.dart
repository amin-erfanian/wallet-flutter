// Port of views/tools/category/category-list.vue: the categories of one type
// (هزینه / درآمد). Tapping a row edits it; its arrow expands the sub
// categories (each with edit / delete, draggable) and a form to add one.
// Swiping a collapsed row right edits it, left deletes it (deletable ones).
// The eye button turns on reordering: rows get drag handles and swipes stop.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_expansion.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_text_input.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/swipe_action.dart';
import '../../../components/shared/icon_palette_bottom_sheet_component.dart';
import '../../../components/view_component/tools/categories/add_category.dart';
import '../../../components/view_component/tools/categories/category_type_selector.dart';
import '../../../components/view_component/tools/categories/edit_category.dart';
import '../../../constants/icons.dart' as icon_sets;
import '../../../stores/category/category_notifier.dart';
import '../../../theme/palette_tokens.dart' show iconColors;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/js_array.dart';

typedef _Rec = Map<String, dynamic>;

class CategoryListView extends ConsumerStatefulWidget {
  const CategoryListView({super.key});

  @override
  ConsumerState<CategoryListView> createState() => _CategoryListViewState();
}

class _CategoryListViewState extends ConsumerState<CategoryListView> with SingleTickerProviderStateMixin {
  String _selectedType = 'expense';
  final Set<Object?> _expandedCategories = {};
  bool _isReorderActive = false;

  // the sub-category form of each category
  final Map<Object?, ({String name, String icon})> _subCategoryInputs = {};
  ({String name, String icon}) _getSubCategoryInput(Object? categoryId) =>
      _subCategoryInputs.putIfAbsent(categoryId, () => (name: '', icon: 'miscellaneous'));

  /// The dragged order, shown until the store has the new indexes.
  List<_Rec>? _draggedCategories;
  final Map<Object?, List<_Rec>> _draggedSubCategories = {};

  // @keyframes shake of the active reorder button
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  bool _isCategoryExpanded(Object? id) => _expandedCategories.contains(id);

  void _toggleCategoryExpansion(Object? id) {
    setState(() {
      if (!_expandedCategories.remove(id)) _expandedCategories.add(id);
    });
  }

  void _toggleReorderButtons() {
    setState(() => _isReorderActive = !_isReorderActive);
    if (_isReorderActive) {
      _shake.repeat();
    } else {
      _shake
        ..stop()
        ..value = 0;
    }
  }

  Future<void> _handleAddSubCategory(_Rec category) async {
    final input = _getSubCategoryInput(category['id']);
    if (input.name.trim().isEmpty) return;

    final newSubCategory = <String, dynamic>{
      'name': input.name,
      'icon': input.icon,
      'parentId': category['id'],
      'type': category['type'],
      'color': 'inherit',
    };
    try {
      await ref.read(categoryProvider.notifier).addCategory(newSubCategory);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _subCategoryInputs[category['id']] = (name: '', icon: 'miscellaneous'));
    }
  }

  Future<void> _openSubCategoryIcons(_Rec category) => showIconPaletteBottomSheet(
        context,
        title: 'انتخاب آیکون',
        mode: 'icon',
        icons: [for (final i in icon_sets.categories) i],
        selectedIcon: _getSubCategoryInput(category['id']).icon,
        onIcon: (icon) => setState(() {
          final input = _getSubCategoryInput(category['id']);
          _subCategoryInputs[category['id']] = (name: input.name, icon: icon);
        }),
      );

  Future<void> _editCategory(_Rec category) => showEditCategory(context, category);

  Future<void> _handleDeleteCategory(_Rec category) => showConfirmationModal(
        context,
        variant: ConfirmationVariant.danger,
        title: 'آیا نسبت به حذف دسته‌بندی اطمینان دارین؟',
        confirmText: 'حذف کن!',
        cancelText: 'نه! بیخیال',
        onConfirm: () => ref.read(categoryProvider.notifier).deleteCategory(category),
      );

  // Saves the dragged order as the categories' indexes (synced to the server)
  void _updateOrder(List<_Rec> list, int oldIndex, int newIndex, {Object? parentId}) {
    final reordered = [...list];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    setState(() {
      if (parentId == null) {
        _draggedCategories = reordered;
      } else {
        _draggedSubCategories[parentId] = reordered;
      }
    });
    ref.read(categoryProvider.notifier).reorderCategories(reordered).whenComplete(() {
      if (!mounted) return;
      setState(() {
        if (parentId == null) {
          _draggedCategories = null;
        } else {
          _draggedSubCategories.remove(parentId);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final categoryTree = ref.watch(categoryProvider.select((s) => s.categoryTree));
    final typedCategories = _draggedCategories ??
        jsSorted(categoryTree.where((c) => c['type'] == _selectedType), compareByIndex);

    return Column(
      children: [
        BaseReturnHeader(
          title: 'دسته‌بندی‌ها',
          returnPath: '/tools',
          appendCorner: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                key: const ValueKey('category-add'),
                onTap: () => showAddCategory(context, selectedType: _selectedType),
                child: const BaseIcon('add-square', size: 28, color: Color(0xFFFAFAFA)),
              ),
              SizedBox(width: space(2)),
              GestureDetector(
                key: const ValueKey('category-reorder'),
                onTap: _toggleReorderButtons,
                child: AnimatedBuilder(
                  animation: _shake,
                  builder: (context, child) {
                    final v = _shakeValue(_shake.value);
                    return Transform.translate(
                      offset: Offset(v, 0),
                      child: Transform.rotate(angle: v * math.pi / 180, child: child),
                    );
                  },
                  child: const BaseIcon('view', size: 24, color: Color(0xFFFAFAFA)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
            buildDefaultDragHandles: false,
            header: Padding(
              padding: EdgeInsets.only(bottom: space(4)),
              child: CategoryTypeSelector(
                type: _selectedType,
                onChanged: (type) => setState(() => _selectedType = type),
                incomeColor: p.primary,
                backgroundColor: p.surfaceContainer,
                hasShadow: true,
                buttonPadding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
              ),
            ),
            itemCount: typedCategories.length,
            onReorderItem: (oldIndex, newIndex) => _updateOrder(typedCategories, oldIndex, newIndex),
            proxyDecorator: (child, index, animation) =>
                Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
            itemBuilder: (context, index) {
              final category = typedCategories[index];
              return Padding(
                key: ValueKey(category['id']),
                padding: EdgeInsets.only(bottom: index == typedCategories.length - 1 ? 0 : space(2)),
                child: _categoryItem(p, category, index),
              );
            },
          ),
        ),
      ],
    );
  }

  // @keyframes shake: -1 / +1 (px and deg) every 10%, at rest at 0% and
  // 100%, each step eased (ease-in-out)
  static double _shakeValue(double t) {
    double at(int k) => (k == 0 || k >= 10) ? 0 : (k.isOdd ? -1 : 1);
    final k = (t * 10).floor().clamp(0, 9);
    final u = Curves.easeInOut.transform(t * 10 - k);
    return at(k) + (at(k + 1) - at(k)) * u;
  }

  Widget _categoryItem(PoolatoColors p, _Rec category, int index) {
    final expanded = _isCategoryExpanded(category['id']);
    final subCategories = [for (final s in category['subCategories'] as List? ?? const []) s as _Rec];
    const handleDuration = Duration(milliseconds: 250);

    final header = GestureDetector(
      key: ValueKey('category-${category['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _editCategory(category),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(6)),
        color: p.surfaceContainer,
        child: Row(
          children: [
            // collapsed, with the item's gap cancelled, so showing/hiding it
            // slides the content instead of jumping
            AnimatedContainer(
              duration: handleDuration,
              width: _isReorderActive ? 20 + space(2) : 0,
              child: AnimatedOpacity(
                duration: handleDuration,
                opacity: _isReorderActive ? 1 : 0,
                child: UnconstrainedBox(
                  constrainedAxis: Axis.vertical,
                  alignment: AlignmentDirectional.centerStart,
                  clipBehavior: Clip.hardEdge,
                  child: ReorderableDragStartListener(
                    index: index,
                    enabled: _isReorderActive,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: space(2)),
                      child: BaseIcon('drag', size: 20, color: p.textOnMain30),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _categoryColor(p, category['color']),
              ),
              child: BaseIcon('${category['icon']}', key: ValueKey(category['icon']), size: 18, color: Colors.white),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: Text(
                '${category['name'] ?? ''}',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10),
              ),
            ),
            SizedBox(width: space(2)),
            GestureDetector(
              key: ValueKey('category-expand-${category['id']}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _toggleCategoryExpansion(category['id']),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (subCategories.isNotEmpty) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 66),
                      child: Text(
                        '(${subCategories.length} زیر مجموعه)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.left,
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 10, color: p.textOnMain40),
                      ),
                    ),
                    SizedBox(width: space(1)),
                  ],
                  AnimatedRotation(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.ease,
                    // arrow-right turned down (90deg), up when open (-90deg)
                    turns: expanded ? -0.25 : 0.25,
                    child: BaseIcon('arrow-right', size: 20, color: p.secondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return SwipeAction(
      borderRadius: BorderRadius.circular(space(2)),
      leftDirection: category['canDelete'] == true && !expanded && !_isReorderActive,
      rightDirection: !expanded && !_isReorderActive,
      onSwipeLeft: () => _handleDeleteCategory(category),
      onSwipeRight: () => _editCategory(category),
      leftAction: const Text('ویرایش'),
      rightAction: const Text('حذف'),
      child: BaseExpansion(
        header: header,
        expanded: expanded,
        defaultExpansion: false,
        contentBelow: _subContent(p, category, subCategories),
      ),
    );
  }

  /// `var(--icon-color-<name>, var(--palette-primary))`
  Color _categoryColor(PoolatoColors p, Object? name) =>
      name == 'bank' ? p.icon('bank') : (iconColors['$name'] ?? p.primary);

  Widget _subContent(PoolatoColors p, _Rec category, List<_Rec> stored) {
    final subCategories = _draggedSubCategories[category['id']] ?? stored;
    final input = _getSubCategoryInput(category['id']);

    Widget iconBox(Widget child, {Color? color}) => Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color ?? p.surface, borderRadius: BorderRadius.circular(space(2))),
          child: child,
        );

    return Container(
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(space(2))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (subCategories.isNotEmpty)
            Container(
              padding: EdgeInsets.fromLTRB(space(5), space(2), space(5), space(3)),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: subCategories.length,
                onReorderItem: (oldIndex, newIndex) =>
                    _updateOrder(subCategories, oldIndex, newIndex, parentId: category['id']),
                proxyDecorator: (child, index, animation) => Transform.scale(
                  scale: 1.02,
                  child: Material(color: p.surfaceContainer, child: child),
                ),
                itemBuilder: (context, index) {
                  final subCategory = subCategories[index];
                  return Padding(
                    key: ValueKey(subCategory['id']),
                    padding: EdgeInsets.only(bottom: index == subCategories.length - 1 ? 0 : space(1.5)),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: EdgeInsets.only(left: space(2)),
                            child: BaseIcon('drag', size: 16, color: p.textOnMain30),
                          ),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              iconBox(
                                BaseIcon(
                                  '${subCategory['icon']}',
                                  key: ValueKey(subCategory['icon']),
                                  size: 16,
                                  color: p.textOnMain30,
                                ),
                                color: p.border10,
                              ),
                              SizedBox(width: space(3)),
                              Flexible(
                                child: Text(
                                  '${subCategory['name'] ?? ''}',
                                  style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20),
                                ),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          key: ValueKey('subcategory-edit-${subCategory['id']}'),
                          onTap: () => _editCategory(subCategory),
                          child: BaseIcon('edit', size: 16, color: p.secondary),
                        ),
                        SizedBox(width: space(3)),
                        GestureDetector(
                          key: ValueKey('subcategory-delete-${subCategory['id']}'),
                          onTap: () => _handleDeleteCategory(subCategory),
                          child: BaseIcon('trash-bin', size: 16, color: p.error),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(5)),
            child: Row(
              children: [
                GestureDetector(
                  key: ValueKey('subcategory-icon-${category['id']}'),
                  onTap: () => _openSubCategoryIcons(category),
                  child: iconBox(BaseIcon(input.icon, key: ValueKey(input.icon), size: 16, color: p.textOnMain30)),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: BaseTextInput(
                    key: ValueKey('input-sub-content-${category['id']}'),
                    placeholder: 'زیر مجموعه جدید..',
                    value: input.name,
                    onChanged: (name) => setState(() => _subCategoryInputs[category['id']] = (name: name, icon: input.icon)),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _handleAddSubCategory(category),
                    append: GestureDetector(
                      key: ValueKey('subcategory-add-${category['id']}'),
                      onTap: () => _handleAddSubCategory(category),
                      child: iconBox(BaseIcon('add', size: 16, color: p.textOnMain30)),
                    ),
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
