// Port of views/tools/import-tx/transaction.vue: a row read from the import
// file. Vue quirk kept: the icon's background is --icon-color-<the icon's
// name> (so mostly the primary colour).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../theme/palette_tokens.dart' show iconColors;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';

class ImportTransaction extends ConsumerWidget {
  const ImportTransaction({
    super.key,
    required this.category,
    this.subCategory,
    required this.resource,
    this.destination,
    required this.amount,
    this.currency = '',
    this.type,
    this.date,
    this.description = '',
  });

  final Map<String, dynamic> category;
  final Map<String, dynamic>? subCategory;
  final Map<String, dynamic> resource;
  final Map<String, dynamic>? destination;
  final Object? amount;
  final String currency;
  final String? type;
  final String? date;
  final String description;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    // saved in its wallet's unit, shown like everywhere in the main one of
    // toman and rial
    final shownUnit = ref.watch(mainCurrencyProvider).toMainUnit(amount, currency);
    final shownNumber = jsNumber(shownUnit.amount);
    final shownAmount = jsNum(jsRound((shownNumber.isNaN ? 0 : shownNumber) * 100) / 100);
    final iconName = category['icon'];
    final background = iconColors[iconName] ?? p.primary;
    final subName = subCategory?['name'];
    final hasSub = subName is String && subName.isNotEmpty;
    final title = hasSub ? subName : (category['name'] is String && category['name'] != '' ? category['name'] : 'بدون دسته‌بندی');
    final amountColor = switch (type) {
      'income' => p.success,
      'expense' => p.error,
      _ => p.textOnMain20,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: background),
              child: BaseIcon('${subCategory?['icon'] ?? category['icon'] ?? 'miscellaneous'}', size: 20, color: p.textOnMinor10),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '$title '),
                      if (hasSub)
                        TextSpan(text: '(${category['name']})', style: TextStyle(fontSize: 12, color: p.textOnMain30)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 14, fontWeight: FontWeight.w500, color: p.textOnMain10),
                  ),
                  SizedBox(height: space(1)),
                  Text(
                    '${resource['name'] ?? 'بدون مبدا'}${destination != null ? ' به ${destination!['name']}' : ''}',
                    maxLines: 1,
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
                      '${formatNumberWithCommas(shownAmount)}${type == 'expense' ? '-' : ''}',
                      softWrap: false,
                      style: TextStyle(fontFamily: kFontFamily, fontSize: 16, fontWeight: FontWeight.w500, color: amountColor),
                    ),
                    SizedBox(width: space(2)),
                    Text('${shownUnit.currency ?? ''}',
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain20)),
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
            child: Text(description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30)),
          ),
        ],
      ],
    );
  }
}
