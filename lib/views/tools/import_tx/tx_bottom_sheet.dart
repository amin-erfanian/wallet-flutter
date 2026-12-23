// Port of views/tools/import-tx/tx-bottom-sheet.vue: a full sheet listing
// the read / acceptable / problematic rows (20 at a time), each with its row
// number and the reasons it can't be imported.
import 'package:flutter/material.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/js_values.dart';
import 'transaction.dart';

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

Future<void> showTxBottomSheet(BuildContext context, {required String title, required List<Map<String, dynamic>> transactions}) =>
    showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      title: title,
      builder: (_) => TxBottomSheet(transactions: transactions),
    );

class TxBottomSheet extends StatefulWidget {
  const TxBottomSheet({super.key, required this.transactions});

  final List<Map<String, dynamic>> transactions;

  @override
  State<TxBottomSheet> createState() => _TxBottomSheetState();
}

class _TxBottomSheetState extends State<TxBottomSheet> {
  static const int _batchSize = 20;
  int _currentIndex = 0;

  Map<String, dynamic>? _rec(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final visible = widget.transactions.take(_currentIndex + _batchSize).toList();
    final hasMore = visible.length < widget.transactions.length;
    return ColoredBox(
      color: p.surface,
      child: ListView(
        padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(4)),
        children: [
          Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
            child: DefaultTextStyle(
              style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [const Text('تعداد'), Text('${widget.transactions.length}')],
              ),
            ),
          ),
          for (var i = 0; i < visible.length; i++) ...[
            SizedBox(height: i == 0 ? space(4) : space(3)),
            _item(p, visible[i]),
          ],
          if (hasMore)
            Builder(builder: (context) {
              // the sentinel came into view
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _currentIndex += _batchSize);
              });
              return const SizedBox(height: 10);
            }),
        ],
      ),
    );
  }

  Widget _item(PoolatoColors p, Map<String, dynamic> item) {
    final causes = [for (final c in item['cause'] as List? ?? const []) '$c'];
    final rowNumber = jsNumber(item['row']);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainer),
          child: Text(jsTruthy(rowNumber) ? '${item['row']}' : '-',
              style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
        ),
        SizedBox(width: space(1)),
        Expanded(
          child: Container(
            padding: EdgeInsets.all(space(3)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ImportTransaction(
                  category: _rec(item['category']) ?? const {},
                  subCategory: _rec(item['subCategory']),
                  resource: _rec(item['resource']) ?? const {},
                  destination: _rec(item['destination']),
                  amount: item['amount'],
                  currency: '${item['currency'] ?? ''}',
                  type: item['type'] as String?,
                  date: item['date'] as String?,
                  description: '${item['description'] ?? ''}',
                ),
                if (causes.isNotEmpty) ...[
                  SizedBox(height: space(2)),
                  Wrap(
                    spacing: space(2),
                    runSpacing: space(2),
                    children: [
                      for (final cause in causes)
                        Container(
                          padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
                          decoration: BoxDecoration(
                            color: p['error-container'],
                            borderRadius: BorderRadius.circular(space(1)),
                          ),
                          child: Text(importCauseLabels[cause] ?? cause,
                              style: PoolatoTypography.vLabelSmall.copyWith(color: p.error)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
