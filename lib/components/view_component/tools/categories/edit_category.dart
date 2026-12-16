// Port of components/view-component/tools/categories/edit-category.vue: a 70%
// sheet to rename (not a permanent category), re-icon and recolour (not a sub
// category, which shows its parent's colour) a category, or delete it.
// The title keeps the Vue typo (دسسته‌بندی).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../stores/category/category_notifier.dart';
import '../../../../theme/typography.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/title_display_component.dart';

Future<void> showEditCategory(BuildContext context, Map<String, dynamic> category) {
  return showPoolatoSheet<void>(
    context,
    size: const SheetSize.percent(70),
    title: 'ویرایش دسسته‌بندی',
    builder: (_) => EditCategory(category: category),
  );
}

class EditCategory extends ConsumerStatefulWidget {
  const EditCategory({super.key, required this.category});

  final Map<String, dynamic> category;

  @override
  ConsumerState<EditCategory> createState() => _EditCategoryState();
}

class _EditCategoryState extends ConsumerState<EditCategory> {
  late Map<String, dynamic> _category = {...widget.category};

  bool get _isPermanentCategory => widget.category['canDelete'] != true;
  bool get _isSubCategory => widget.category['parentId'] != null && widget.category['parentId'] != '';

  String get _categoryColor {
    if (!_isSubCategory) return '${_category['color']}';
    final parent = ref
        .read(categoryProvider)
        .sortedCategories
        .where((c) => c['id'] == widget.category['parentId'])
        .firstOrNull;
    return '${parent?['color']}';
  }

  bool _buttonLoading = false;
  bool _isLoadingComplete = false;
  bool _isDeleteButtonLoading = false;
  bool _isDeleteButtonLoadingComplete = false;

  void _set(String key, Object? value) => setState(() => _category = {..._category, key: value});

  Future<void> _handleCategoryEdit() async {
    if (_buttonLoading) return;
    setState(() => _buttonLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(categoryProvider.notifier).editCategory(_category, widget.category);
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _buttonLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  // deletes without asking, like the Vue sheet
  Future<void> _handleCategoryDelete() async {
    if (_isDeleteButtonLoading) return;
    setState(() => _isDeleteButtonLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(categoryProvider.notifier).deleteCategory(_category);
      if (mounted) setState(() => _isDeleteButtonLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleteButtonLoading = false;
          _isDeleteButtonLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TitleDisplay(
          name: '${_category['name'] ?? ''}',
          onName: (v) => _set('name', v),
          icon: '${_category['icon'] ?? 'miscellaneous'}',
          onIcon: (v) => _set('icon', v),
          color: _categoryColor,
          onColor: (v) => _set('color', v),
          dataLabel: 'نام دسته‌بندی',
          isNameDisabled: _isPermanentCategory,
          isColorDisabled: _isSubCategory,
        ),
        const Spacer(),
        Padding(
          padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
          child: Row(
            children: [
              Expanded(
                child: BaseButton(
                  key: const ValueKey('category-edit'),
                  isBlock: true,
                  isLoading: _buttonLoading,
                  loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                  onPressed: _handleCategoryEdit,
                  child: const Text('ویرایش'),
                ),
              ),
              SizedBox(width: space(4)),
              GestureDetector(
                key: const ValueKey('category-delete'),
                onTap: _handleCategoryDelete,
                child: Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                  child: _isDeleteButtonLoading
                      ? LoadingCircleTick(isLoadingComplete: _isDeleteButtonLoadingComplete)
                      : const BaseIcon('trash-bin', size: 24, color: Color(0xFFFFFFFF)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
