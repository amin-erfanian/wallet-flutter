// Port of views/tools/import-tx/tx-bottom-sheet.vue + use-import-rows.js: a
// full page with the file's rows in three lists (all, importable, with a
// problem), each row with its number in the file and why it can't be imported.
// The Vue lists load in batches of 50 while scrolling; here the list is lazy.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_sheet_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../composables/use_main_currency.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';

const Map<String, String> importCauseLabels = {
  'amount_missing': 'مبلغ خالی است',
  'amount_invalid': 'فرمت مبلغ معتبر نیست',
  'amount_non_positive': 'مبلغ باید بیشتر از صفر باشد',
  'currency_invalid': 'واحد پولی معتبر نیست',
  'currency_required': 'واحد پولی الزامی است',
  'type_missing': 'نوع تراکنش خالی است',
  'type_invalid': 'نوع تراکنش معتبر نیست',
  'category_missing': 'دسته‌بندی خالی است',
  'category_not_found': 'دسته‌بندی یافت نشد',
  'resource_missing': 'کیف پول خالی است',
  'resource_not_found': 'کیف پول مبدا یافت نشد',
  'destination_not_found': 'کیف پول مقصد یافت نشد',
  'transfer_contact_endpoints_invalid': 'انتقال مخاطب: باید فقط یک سمت مخاطب باشد',
  'transfer_contact_not_found': 'مخاطب انتقال یافت نشد',
  'date_missing': 'تاریخ خالی است',
  'date_invalid': 'فرمت تاریخ معتبر نیست',
  'commission_invalid': 'فرمت کارمزد معتبر نیست',
  'remaining_balance_invalid': 'فرمت مانده معتبر نیست',
  'description_too_long': 'توضیحات نباید بیشتر از ۳۰۰ کاراکتر باشد',
};

/// [transactions] is every row of the file (one with a cause can't be saved);
/// [activeList] the list that was tapped: read / accepted / problematic.
Future<void> showTxBottomSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> transactions,
  String activeList = 'read',
}) =>
    showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => TxBottomSheet(transactions: transactions, activeList: activeList),
    );

class TxBottomSheet extends ConsumerStatefulWidget {
  const TxBottomSheet({super.key, required this.transactions, this.activeList = 'read'});

  final List<Map<String, dynamic>> transactions;
  final String activeList;

  @override
  ConsumerState<TxBottomSheet> createState() => _TxBottomSheetState();
}

class _TxBottomSheetState extends ConsumerState<TxBottomSheet> {
  late String _activeList = widget.activeList;

  static List<Object?> _causes(Map<String, dynamic> item) => item['cause'] as List? ?? const [];

  late final Map<String, List<Map<String, dynamic>>> _lists = {
    'read': widget.transactions,
    'accepted': [for (final t in widget.transactions) if (_causes(t).isEmpty) t],
    'problematic': [for (final t in widget.transactions) if (_causes(t).isNotEmpty) t],
  };

  String get _emptyText {
    if (_lists['read']!.isEmpty) {
      return 'فایل اکسل را که بارگذاری کنی، تراکنش‌هایش اینجا نشان داده می‌شود.';
    }
    return _activeList == 'problematic' ? 'هیچ تراکنشی مشکل ندارد.' : 'هیچ تراکنش قابل ثبتی در این فایل نیست.';
  }

  ({String amount, String currency}) _describeAmount(MainCurrency main, Object? amount, Object? currency) {
    // empty or not a number in the file
    if (amount is! num) return (amount: '-', currency: '');
    // in the main one of toman and rial, like everywhere
    final shown = main.toMainUnit(amount, currency);
    final number = jsNumber(shown.amount);
    final rounded = jsNum(jsRound((number.isNaN ? 0 : number) * 100) / 100);
    return (amount: formatNumberWithCommas(rounded), currency: '${shown.currency ?? ''}');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final rows = _lists[_activeList]!;
    final hasHint = _activeList == 'problematic';
    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseSheetHeader(
            title: 'تراکنش‌های فایل',
            backgroundColor: p.surfaceContainer,
            onBack: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(space(4), space(1), space(4), space(3)),
            child: BaseTabSwitcher(
              tabs: [
                (key: 'read', label: 'همه (${_lists['read']!.length})'),
                (key: 'accepted', label: 'قابل ثبت (${_lists['accepted']!.length})'),
                (key: 'problematic', label: 'دارای مشکل (${_lists['problematic']!.length})'),
              ],
              value: _activeList,
              onChanged: (v) => setState(() => _activeList = v),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Padding(
                    padding: EdgeInsets.all(space(8)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BaseIcon('document-text.outline', size: 40, color: p.onSurfaceVariant),
                        SizedBox(height: space(3)),
                        Text(_emptyText,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontFamily: kFontFamily, fontSize: 14, height: 24 / 14, color: p.onSurfaceVariant)),
                      ],
                    ),
                  )
                : ListView.builder(
                    // another list starts from its top
                    key: ValueKey('import-rows-$_activeList'),
                    padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(6)),
                    itemCount: rows.length + (hasHint ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (hasHint && i == 0) {
                        return Padding(
                          padding: EdgeInsets.only(top: space(1), bottom: space(2)),
                          child: Text(
                            'این ردیف‌ها ثبت نمی‌شوند. می‌توانید آن‌ها را در فایل اکسل اصلاح و دوباره بارگذاری کنید.',
                            style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                          ),
                        );
                      }
                      final index = hasHint ? i - 1 : i;
                      return _item(p, main, rows[index], isLast: index == rows.length - 1);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color background, Color color) => Container(
        padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 18 / 11, color: color)),
      );

  Widget _item(PoolatoColors p, MainCurrency main, Map<String, dynamic> item, {required bool isLast}) {
    final category = item['category'] as Map? ?? const {};
    final subCategory = item['subCategory'] as Map?;
    final resource = item['resource'] as Map? ?? const {};
    final destination = item['destination'] as Map?;
    final shown = _describeAmount(main, item['amount'], item['currency']);
    final description = '${item['description'] ?? ''}';
    final causes = {for (final c in _causes(item)) importCauseLabels['$c'] ?? '$c'};
    final row = jsNumber(item['row']);
    final secondary = TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, color: p.onSurfaceVariant);
    final amountColor = switch (item['type']) {
      'income' => p.success,
      'expense' => p.error,
      _ => p.onSurface,
    };

    return Container(
      padding: EdgeInsets.symmetric(vertical: space(3)),
      decoration: isLast ? null : BoxDecoration(border: Border(bottom: BorderSide(color: p['surface-outline-variant']))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.iconOrPrimary(category['color'])),
                child: BaseIcon('${category['icon'] ?? 'miscellaneous'}', size: 20, color: const Color(0xFFFAFAFA)),
              ),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subCategory != null
                          ? '${category['name'] ?? ''} / ${subCategory['name'] ?? ''}'
                          : '${category['name'] ?? ''}',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: kFontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          height: 20 / 14,
                          color: p.onSurface),
                    ),
                    SizedBox(height: space(1)),
                    Text(
                      destination != null
                          ? '${resource['name'] ?? ''} به ${destination['name'] ?? ''}'
                          : '${resource['name'] ?? ''}',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: secondary,
                    ),
                  ],
                ),
              ),
              SizedBox(width: space(3)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${shown.amount} '),
                      TextSpan(
                          text: shown.currency, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
                    ]),
                    softWrap: false,
                    style: TextStyle(
                        fontFamily: kFontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        height: 20 / 15,
                        color: amountColor),
                  ),
                  SizedBox(height: space(1)),
                  Text(jsTruthy(item['date']) ? '${item['date']}' : '-', style: secondary),
                ],
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            SizedBox(height: space(2)),
            Text(description,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: secondary.copyWith(height: 20 / 12)),
          ],
          SizedBox(height: space(2)),
          // the row's number in the file is what finds it there
          Wrap(
            spacing: space(1.5),
            runSpacing: space(1.5),
            children: [
              _chip('ردیف ${jsTruthy(row) ? item['row'] : '-'}', p['surface-container-lowest'], p.onSurfaceVariant),
              for (final cause in causes) _chip(cause, p['error-container'], p.error),
            ],
          ),
        ],
      ),
    );
  }
}
