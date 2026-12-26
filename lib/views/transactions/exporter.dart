// Port of views/transactions/exporter.vue (2.0 restyle): the export sheet.
// Picks Excel or PDF and exports the transactions the transactions page shows
// (newest first, with each wallet's balance after it), named after the
// filter's dates.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_tab_switcher.dart';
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
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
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
  static const List<TabItem> _outputTabs = [
    (key: 'excel', label: 'اکسل (XLSX)'),
    (key: 'pdf', label: 'پی‌دی‌اف (PDF)'),
  ];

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
    final small = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    // the transactions the page's filters show, as a file
    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(3), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('خروجی تراکنش‌ها', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(1)),
          Text('از تراکنش‌هات فایل اکسل یا PDF بگیر.', style: small),
          SizedBox(height: space(4)),
          // a label over a box, like base-text-input-new
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(1)),
            child: Text('قالب فایل', style: small),
          ),
          SizedBox(height: space(1.5)),
          BaseTabSwitcher(
            key: const ValueKey('export-format'),
            tabs: _outputTabs,
            value: _selectedOutput,
            // like the rates, loans, checks and notes pages' tabs
            backgroundColor: p.onSurfaceVariant.withValues(alpha: 0.12),
            onChanged: (key) => setState(() => _selectedOutput = key),
          ),
          SizedBox(height: space(4)),
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.symmetric(horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: p['surface-container-lowest'],
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Row(
              children: [
                Expanded(child: Text('تعداد تراکنش‌های خروجی', style: small)),
                SizedBox(width: space(3)),
                Text(
                  '${widget.transactions.length}',
                  key: const ValueKey('export-count'),
                  style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface),
                ),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(1)),
            child: Row(
              children: [
                BaseIcon('info-circle', size: 16, color: p.onSurfaceVariant),
                SizedBox(width: space(1.5)),
                Expanded(
                  child: Text(
                    'برای تغییر تراکنش‌های خروجی، فیلتر صفحه تراکنش‌ها را تغییر دهید.',
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          BaseButton(
            key: const ValueKey('export-submit'),
            isBlock: true,
            disabled: widget.transactions.isEmpty,
            onPressed: _getExport,
            child: const Text('دریافت فایل گزارش'),
          ),
        ],
      ),
    );
  }
}
