// Port of views/transactions/exporter.vue: the گزارش گیری sheet. Picks Excel
// or PDF and exports the transactions the transactions page shows (newest
// first, with each wallet's balance after it), named after the filter's
// dates.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../composables/use_main_currency.dart';
import '../../modules/transaction_exporter/transaction_exporter.dart';
import '../../stores/transaction/transaction_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';

Future<void> showExporter(
  BuildContext context, {
  required List<Map<String, dynamic>> transactions,
  Map<String, dynamic> dateRange = const {'from': '', 'to': ''},
}) =>
    showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      title: 'گزارش گیری',
      builder: (_) => Exporter(transactions: transactions, dateRange: dateRange),
    );

class Exporter extends ConsumerStatefulWidget {
  const Exporter({super.key, required this.transactions, this.dateRange = const {'from': '', 'to': ''}});

  final List<Map<String, dynamic>> transactions;
  final Map<String, dynamic> dateRange;

  @override
  ConsumerState<Exporter> createState() => _ExporterState();
}

class _ExporterState extends ConsumerState<Exporter> {
  String _selectedOutput = 'excel';

  int _byDateDesc(Map<String, dynamic> a, Map<String, dynamic> b) {
    try {
      return (jalaaliDateToComparable('${b['date']}') - jalaaliDateToComparable('${a['date']}')).sign;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _getExport() async {
    try {
      final remaining = ref.read(remainingBalanceProvider);
      final sorted = [
        for (final t in jsSorted(widget.transactions, _byDateDesc)) {...t, 'remainingResourceBalance': remaining.get(t['id'])},
      ];
      final first = widget.dateRange['from'];
      final last = widget.dateRange['to'];
      final filterDescription = jsTruthy(first) && jsTruthy(last) ? '$first تا $last' : 'تمام تراکنش‌ها';
      final exporter = TransactionExporter(ref.read(mainCurrencyProvider));
      if (_selectedOutput == 'excel') {
        await exporter.exportToXLSX(sorted, filterDescription);
      } else {
        await exporter.exportToPDF(sorted, filterDescription);
      }
    } catch (error) {
      debugPrint('Export failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10);
    BoxDecoration card() => BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(4)),
          boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
        );

    Widget display(String key, String label) => Expanded(
          child: GestureDetector(
            key: ValueKey('export-$key'),
            onTap: () => setState(() => _selectedOutput = key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              padding: EdgeInsets.all(space(2)),
              decoration: BoxDecoration(
                color: _selectedOutput == key ? p.surface : null,
                borderRadius: BorderRadius.circular(space(3)),
              ),
              child: Text(label, textAlign: TextAlign.center, style: body),
            ),
          ),
        );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMaxWidth),
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(space(8), space(6), space(8), space(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
                      child: Column(
                        children: [
                          Text('گزارش گیری از تراکنش‌ها', textAlign: TextAlign.center, style: body),
                          Text(
                            'شما میتونین از داده‌های تراکنش‌های خودتون خروجی اکسل یا pdf بگیرین.',
                            textAlign: TextAlign.center,
                            style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: space(5)),
                    Container(
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
                      decoration: card(),
                      child: Row(children: [
                        display('excel', 'اکسل (XLSX)'),
                        SizedBox(width: space(4)),
                        display('pdf', 'پی‌دی‌اف (PDF)'),
                      ]),
                    ),
                    SizedBox(height: space(5)),
                    Container(
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(7)),
                      decoration: card(),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('تعداد تراکنش‌های خروجی:', style: body),
                          Text('${widget.transactions.length}', key: const ValueKey('export-count'), style: body),
                        ],
                      ),
                    ),
                    SizedBox(height: space(5)),
                    Container(
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(7)),
                      decoration: card(),
                      child: Row(
                        children: [
                          BaseIcon('info', size: 26, color: p['warning']),
                          SizedBox(width: space(4)),
                          Expanded(
                            child: Text(
                              'برای تغییر تراکنش‌های انتخاب شده فیلتر صفحه تراکنش‌ها رو تغییر بدین.',
                              style: body,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: space(5)),
                    const Spacer(),
                    BaseButton(
                      key: const ValueKey('export-submit'),
                      isBlock: true,
                      backgroundColor: p.primary,
                      disabled: widget.transactions.isEmpty,
                      onPressed: _getExport,
                      child: const Text('دریافت فایل گزارش'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
