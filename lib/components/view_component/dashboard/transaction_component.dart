// Port of components/view-component/dashboard/transaction.component.vue: a
// transaction row of the dashboard (the latest-transactions widget). The
// category icon on its colour (a sub category takes its parent's), the
// category (+ parent) and wallet names, the amount coloured by type (an
// expense gets a trailing '-') with the date, and the description.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';
import '../../../stores/category/category_notifier.dart';
import '../../../theme/palette_tokens.dart' show iconColors;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../common/base/base_icon.dart';

class DashboardTransaction extends ConsumerWidget {
  const DashboardTransaction({
    super.key,
    required this.category,
    required this.resource,
    required this.amount,
    this.type,
    this.date,
    this.description = '',
    this.onTap,
  });

  final Map<String, dynamic>? category;
  final Map<String, dynamic>? resource;
  final Object? amount;
  final String? type;
  final String? date;
  final String description;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final parentId = category?['parentId'];
    Map<String, dynamic>? parentCategory;
    if (parentId != null && parentId != '') {
      for (final c in ref.watch(categoryProvider.select((s) => s.sortedCategories))) {
        if (c['id'] == parentId) parentCategory = c;
      }
    }
    // a toman wallet's transaction shows rial when rial is the main currency
    final shownAmount = ref.watch(mainCurrencyProvider).toMainUnit(amount, resource?['currency']);
    final categoryColor = parentCategory != null ? parentCategory['color'] : category?['color'];
    // var(--icon-color-<color>, var(--palette-primary))
    final iconBackground =
        iconColors.containsKey(categoryColor) || categoryColor == 'bank' ? p.icon('$categoryColor') : p.primary;

    final amountColor = switch (type) {
      'income' => p.success,
      'expense' => p.error,
      _ => p.textOnMain20,
    };
    final categoryName = category?['name'];
    final resourceName = resource?['name'];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: iconBackground),
                  child: BaseIcon('${category?['icon'] ?? 'miscellaneous'}', size: 20, color: p.textOnMinor10),
                ),
                SizedBox(width: space(2)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: categoryName is String && categoryName.isNotEmpty ? categoryName : 'بدون دسته‌بندی'),
                          if (parentCategory != null)
                            TextSpan(
                              text: ' (${parentCategory['name']})',
                              style: TextStyle(fontSize: 12, color: p.textOnMain30),
                            ),
                        ]),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: kFontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: p.textOnMain10,
                        ),
                      ),
                      SizedBox(height: space(1)),
                      Text(
                        resourceName is String && resourceName.isNotEmpty ? resourceName : 'بدون کیف پول',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain20),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: space(2)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${formatNumberWithCommas(shownAmount.amount)}${type == 'expense' ? '-' : ''}',
                          softWrap: false,
                          style: TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: amountColor,
                          ),
                        ),
                        SizedBox(width: space(2)),
                        Text(
                          '${shownAmount.currency ?? ''}',
                          style: TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: p.textOnMain20,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: space(1)),
                    Text(date ?? '', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                  ],
                ),
              ],
            ),
            if (description.isNotEmpty) ...[
              SizedBox(height: space(2)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: space(2)),
                child: Text(
                  description,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
