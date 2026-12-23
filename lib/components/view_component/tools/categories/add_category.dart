// Port of components/view-component/tools/categories/add-category.vue: a 70%
// sheet with the name / icon / colour, the type switch and افزودن.
// The Vue component stayed mounted and reset its fields after each submit;
// a fresh sheet per open behaves the same.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../plugins/toast/toast.dart';
import '../../../../stores/category/category_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/error_reporter.dart';
import '../../../../utilities/user_facing_error.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/title_display_component.dart';
import 'category_type_selector.dart';

Future<void> showAddCategory(BuildContext context, {String selectedType = 'expense'}) {
  return showPoolatoSheet<void>(
    context,
    size: const SheetSize.percent(70),
    title: 'افزودن دسته‌بندی',
    builder: (_) => AddCategory(selectedType: selectedType),
  );
}

class AddCategory extends ConsumerStatefulWidget {
  const AddCategory({super.key, this.selectedType = 'expense'});

  final String selectedType;

  @override
  ConsumerState<AddCategory> createState() => _AddCategoryState();
}

class _AddCategoryState extends ConsumerState<AddCategory> {
  late Map<String, dynamic> _category = {
    'name': '',
    'type': widget.selectedType,
    'icon': 'miscellaneous',
    'color': 'honeydew',
  };

  bool _buttonLoading = false;
  bool _isLoadingComplete = false;

  void _set(String key, Object? value) => setState(() => _category = {..._category, key: value});

  Future<void> _submitCategory() async {
    if (_buttonLoading) return;
    setState(() => _buttonLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(categoryProvider.notifier).addCategory(_category);
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
      _category = {
        'name': '',
        'type': widget.selectedType,
        'icon': 'miscellaneous',
        'color': 'honeydew',
      };
    } catch (error, stack) {
      // a duplicate, invalid input or the premium sheet already tells the
      // user why; anything else used to fail without a word
      if (!isUserFacing(error)) {
        reportError(error, stackTrace: stack, context: {'where': 'add-category.vue'});
        toast.error('افزودن دسته‌بندی ناموفق بود. لطفا دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _buttonLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        TitleDisplay(
          name: '${_category['name']}',
          onName: (v) => _set('name', v),
          icon: '${_category['icon']}',
          onIcon: (v) => _set('icon', v),
          color: '${_category['color']}',
          onColor: (v) => _set('color', v),
          dataLabel: 'نام دسته‌بندی',
        ),
        Padding(
          padding: EdgeInsets.all(space(8)),
          child: Row(
            children: [
              Text(
                'نوع دسته‌بندی:',
                style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain20, fontWeight: FontWeight.w600),
              ),
              SizedBox(width: space(2)),
              const Spacer(),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 200),
                child: IntrinsicWidth(
                  child: CategoryTypeSelector(
                    type: '${_category['type']}',
                    onChanged: (v) => _set('type', v),
                    incomeColor: p.success,
                    backgroundColor: p.surface,
                    activeTextColor: const Color(0xFFFAFAFA),
                    buttonPadding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(4)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        Padding(
          padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
          child: BaseButton(
            key: const ValueKey('category-submit'),
            isBlock: true,
            isLoading: _buttonLoading,
            loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
            onPressed: _submitCategory,
            child: const Text('افزودن'),
          ),
        ),
      ],
    );
  }
}
