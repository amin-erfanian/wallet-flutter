// Port of components/view-component/transactions/subcategories-bottom-sheet.vue
// (80% sheet): the head category and its sub categories; tapping one shows
// its transactions (completes with it). Deleted sub categories still show
// when they have transactions in the list. Without sub categories:
// "مدیریت دسته‌بندی‌ها" opens the categories page.
// Vue quirk kept: a sub category's icon is white on the surface colour.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../router/config/route_names.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_icon.dart';
import '../../shared/titled_transaction_list.dart' show paletteColor;

Future<Map<String, dynamic>?> showSubcategoriesBottomSheet(
  BuildContext context, {
  required Map<String, dynamic> headCategory,
  List<Map<String, dynamic>> transactions = const [],
}) {
  return showPoolatoSheet<Map<String, dynamic>>(
    context,
    size: const SheetSize.percent(80),
    builder: (_) => SubcategoriesBottomSheet(headCategory: headCategory, transactions: transactions),
  );
}

class SubcategoriesBottomSheet extends StatelessWidget {
  const SubcategoriesBottomSheet({super.key, required this.headCategory, this.transactions = const []});

  final Map<String, dynamic> headCategory;
  final List<Map<String, dynamic>> transactions;

  /// a transfer category: its "subcategories" are contacts
  bool get _isTransfer => headCategory['isTransfer'] == true;

  // every non-deleted sub category, plus deleted ones that still have
  // transactions in the current list
  List<Map<String, dynamic>> get _visibleSubCategories => [
        for (final sub in headCategory['subCategories'] as List? ?? const [])
          if ((sub as Map)['isDeleted'] != true ||
              transactions.any((t) => (t['category'] as Map?)?['id'] == sub['id']))
            Map<String, dynamic>.from(sub),
      ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final subCategories = _visibleSubCategories;

    Widget card(Map<String, dynamic> category, {Color? iconBackground}) => GestureDetector(
          key: ValueKey('subcategory-${category['id']}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(category),
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: iconBackground ?? p.surface),
                  child: BaseIcon('${category['icon']}', size: 18, color: const Color(0xFFFAFAFA)),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: Text('${category['name']}', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                ),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            Container(
              width: double.infinity,
              color: p.primary,
              padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(6)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.all(space(2)),
                    child: Text(_isTransfer ? 'انتخاب مخاطب' : 'انتخاب زیر مجموعه',
                        style: PoolatoTypography.titleSmall.copyWith(color: const Color(0xFFFAFAFA))),
                  ),
                  SizedBox(height: space(4)),
                  Padding(
                    padding: EdgeInsets.all(space(2)),
                    child: Text(
                      'برای نمایش تراکنش‌های مربوط به هر ${_isTransfer ? 'مخاطب' : 'زیر مجموعه'} روی آن کلیک کنید.',
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.bodySmall.copyWith(color: const Color(0xFFFAFAFA)),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 12,
              top: 8,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: const BaseIcon('close-circle', size: 26, color: Color(0xFFFAFAFA)),
              ),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(space(8), space(8), space(8), space(10)),
            children: [
              card(headCategory, iconBackground: paletteColor(headCategory['color'])),
              SizedBox(height: space(4)),
              Row(
                children: [
                  Expanded(child: Container(height: 1, color: p.textOnMain30)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: space(2)),
                    child: Text(_isTransfer ? 'مخاطبین' : 'زیر مجموعه‌ها', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                  ),
                  Expanded(child: Container(height: 1, color: p.textOnMain30)),
                ],
              ),
              SizedBox(height: space(4)),
              if (subCategories.isNotEmpty)
                for (var i = 0; i < subCategories.length; i++) ...[
                  if (i > 0) SizedBox(height: space(4)),
                  card(subCategories[i]),
                ]
              else ...[
                Padding(
                  padding: EdgeInsets.symmetric(vertical: space(5)),
                  child: Text(
                    'زیر مجموعه‌ای برای این دسته‌بندی اضافه نکردین!',
                    textAlign: TextAlign.center,
                    style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain30),
                  ),
                ),
                SizedBox(height: space(4)),
                BaseButton(
                  size: ButtonSize.medium,
                  isBlock: true,
                  backgroundColor: p.secondary,
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.pushNamed(RouteNames.categories);
                  },
                  child: const Text('مدیریت دسته‌بندی‌ها'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
