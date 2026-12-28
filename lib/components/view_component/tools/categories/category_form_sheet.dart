// Port of components/view-component/tools/categories/category-form-sheet.vue:
// a full page that adds a category or, with [existingCategory], edits it. The
// preview with the name stays in view while the colours and the grouped icons
// scroll, so each pick is seen on the category itself; the actions stay too.
// A permanent category keeps its name and can't be deleted, a sub category is
// always in its parent's colour. Editing also offers deleting it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../constants/icons.dart' as icon_sets;
import '../../../../constants/palette.dart' as palette;
import '../../../../plugins/toast/toast.dart';
import '../../../../stores/category/category_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/error_reporter.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/user_facing_error.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../common/base/base_sheet_header.dart';
import '../../../common/base/base_tab_switcher.dart';
import '../../../common/base/base_text_input_new.dart';
import '../../../general/confirmation_modal.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/form_fields.dart' show sheetKeyboardInset;

const List<TabItem> _typeTabs = [
  (key: 'expense', label: 'هزینه'),
  (key: 'income', label: 'درآمد'),
];

Future<void> _showCategoryForm(BuildContext context, {Map<String, dynamic>? existingCategory, String selectedType = 'expense'}) =>
    showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => CategoryFormSheet(existingCategory: existingCategory, selectedType: selectedType),
    );

Future<void> showAddCategory(BuildContext context, {String selectedType = 'expense'}) =>
    _showCategoryForm(context, selectedType: selectedType);

Future<void> showEditCategory(BuildContext context, Map<String, dynamic> category) =>
    _showCategoryForm(context, existingCategory: category);

class CategoryFormSheet extends ConsumerStatefulWidget {
  const CategoryFormSheet({super.key, this.existingCategory, this.selectedType = 'expense'});

  /// When given, the sheet edits this category instead of adding one
  final Map<String, dynamic>? existingCategory;

  /// the type a new category starts with
  final String selectedType;

  @override
  ConsumerState<CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends ConsumerState<CategoryFormSheet> {
  late Map<String, dynamic> _category = _isEditing
      ? {...widget.existingCategory!}
      : {'name': '', 'type': widget.selectedType, 'icon': 'miscellaneous', 'color': 'peacock'};

  bool _isSaving = false;
  bool _isSaveComplete = false;
  bool _isDeleting = false;
  bool _isDeleteComplete = false;

  bool get _isEditing => widget.existingCategory != null;

  // the ones the app itself relies on keep their name and can't be deleted
  bool get _isPermanent => _isEditing && !jsTruthy(widget.existingCategory!['canDelete']);

  /// The parent of a sub category ({} when it isn't found); null for a head one.
  Map<String, dynamic>? get _parent {
    final parentId = widget.existingCategory?['parentId'];
    if (!jsTruthy(parentId)) return null;
    for (final c in ref.read(categoryProvider).sortedCategories) {
      if (c['id'] == parentId) return c;
    }
    return const {};
  }

  String get _name => '${_category['name'] ?? ''}';

  void _set(String key, Object? value) => setState(() => _category = {..._category, key: value});

  void _showError(Object error, StackTrace stack, String message) {
    // the store already told the user about a duplicate or invalid one
    if (isUserFacing(error)) return;
    reportError(error, stackTrace: stack, context: {'where': 'category-form-sheet.vue'});
    toast.error(message);
  }

  Future<void> _saveCategory() async {
    if (_isSaving || _name.trim().isEmpty) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    try {
      final values = {..._category, 'name': _name.trim()};
      final store = ref.read(categoryProvider.notifier);
      if (_isEditing) {
        await store.editCategory(values, widget.existingCategory!);
      } else {
        await store.addCategory(values);
      }
      if (mounted) setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error, stack) {
      _showError(error, stack, 'ذخیره دسته‌بندی ناموفق بود. لطفا دوباره تلاش کنید.');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف دسته‌بندی اطمینان دارین؟',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (confirmed && mounted) await _deleteCategory();
  }

  Future<void> _deleteCategory() async {
    setState(() => _isDeleting = true);
    final navigator = Navigator.of(context);
    try {
      // the saved one: unsaved changes in the form don't matter anymore
      await ref.read(categoryProvider.notifier).deleteCategory({...widget.existingCategory!});
      if (mounted) setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error, stack) {
      _showError(error, stack, 'حذف دسته‌بندی ناموفق بود. لطفا دوباره تلاش کنید.');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _isDeleteComplete = false;
        });
      }
    }
  }

  // repeat(auto-fill, minmax(<minWidth>, 1fr)), items centered in their cells
  Widget _grid(double minWidth, List<Widget> children) => LayoutBuilder(builder: (context, constraints) {
        final gap = space(2);
        final columns = ((constraints.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, 100);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: space(3),
          // a hair less, so rounding can't push the last one to a new line
          children: [for (final child in children) SizedBox(width: width - 0.01, child: Center(child: child))],
        );
      });

  Widget _section(PoolatoColors p, String title, Widget child) => Padding(
        padding: EdgeInsets.only(bottom: space(6)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
            SizedBox(height: space(3)),
            child,
          ],
        ),
      );

  Widget _colorSwatch(PoolatoColors p, String color) {
    final selected = color == _category['color'];
    final swatch = p.icon(color);
    return Semantics(
      button: true,
      selected: selected,
      label: color,
      child: GestureDetector(
        key: ValueKey('category-color-$color'),
        onTap: () => _set('color', color),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: swatch,
            // a ring of its own colour, with a gap (the first is painted under)
            boxShadow: selected
                ? [
                    BoxShadow(color: swatch, spreadRadius: 4),
                    BoxShadow(color: p.surfaceContainer, spreadRadius: 2),
                  ]
                : null,
          ),
          child: selected ? const BaseIcon('tick', size: 18, color: Color(0xFFFAFAFA)) : null,
        ),
      ),
    );
  }

  Widget _iconButton(PoolatoColors p, String icon, Color shownColor) {
    final selected = icon == _category['icon'];
    return Semantics(
      button: true,
      selected: selected,
      label: icon,
      child: GestureDetector(
        key: ValueKey('category-icon-$icon'),
        onTap: () => _set('icon', icon),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? shownColor : p['surface-container-lowest'],
          ),
          child: BaseIcon(icon, size: 22, color: selected ? const Color(0xFFFAFAFA) : p.onSurface),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final parent = _parent;
    // a sub category is always in its parent's colour
    final shownColor = p.iconOrPrimary(parent != null ? parent['color'] : _category['color']);
    final note = jsTruthy(parent?['name'])
        ? 'زیرمجموعه «${parent!['name']}» است و رنگ آن را دارد.'
        : _isPermanent
            ? 'نام این دسته‌بندی ثابت است، ولی آیکون و رنگش را می‌توانید عوض کنید.'
            : '';

    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.only(bottom: sheetKeyboardInset(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BaseSheetHeader(
            title: _isEditing ? 'ویرایش دسته‌بندی' : 'افزودن دسته‌بندی',
            backgroundColor: p.surfaceContainer,
            onBack: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(space(4), space(1), space(4), 0),
            child: Row(
              children: [
                // looks like the category does in the lists
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: shownColor),
                  child: BaseIcon('${_category['icon'] ?? 'miscellaneous'}', size: 28, color: const Color(0xFFFAFAFA)),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: BaseTextInputNew(
                    name: 'categoryName',
                    placeholder: 'نام دسته‌بندی',
                    clearable: !_isPermanent,
                    disabled: _isPermanent,
                    value: _name,
                    onChanged: (v) => _set('name', v),
                  ),
                ),
              ],
            ),
          ),
          if (note.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), 0),
              child: Text(note, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
            ),
          SizedBox(height: space(4)),
          Container(height: 1, color: p.border10),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), 0),
              children: [
                if (!_isEditing)
                  Padding(
                    padding: EdgeInsets.only(bottom: space(6)),
                    child: BaseTabSwitcher(
                      tabs: _typeTabs,
                      value: '${_category['type']}',
                      onChanged: (v) => _set('type', v),
                    ),
                  ),
                if (parent == null)
                  _section(p, 'رنگ', _grid(40, [for (final color in palette.colors.keys) _colorSwatch(p, color)])),
                for (final group in icon_sets.categoryIconGroups)
                  _section(p, group.title, _grid(48, [for (final icon in group.icons) _iconButton(p, icon, shownColor)])),
              ],
            ),
          ),
          // always reachable, however far the icons are scrolled
          Container(
            padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border10))),
            child: Row(
              children: [
                Expanded(
                  child: BaseButton(
                    key: const ValueKey('category-submit'),
                    isBlock: true,
                    isLoading: _isSaving,
                    disabled: _name.trim().isEmpty,
                    loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                    onPressed: _saveCategory,
                    child: Text(_isEditing ? 'ذخیره تغییرات' : 'افزودن دسته‌بندی'),
                  ),
                ),
                if (_isEditing && !_isPermanent) ...[
                  SizedBox(width: space(3)),
                  Semantics(
                    button: true,
                    label: 'حذف دسته‌بندی',
                    child: GestureDetector(
                      key: const ValueKey('category-delete'),
                      onTap: _isDeleting ? null : _confirmDelete,
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                        child: _isDeleting
                            ? LoadingCircleTick(isLoadingComplete: _isDeleteComplete)
                            : const BaseIcon('trash-bin', size: 24, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
