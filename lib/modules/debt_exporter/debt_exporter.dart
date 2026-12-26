// Port of modules/debt-exporter/index.js: the debts and claims, and the
// transfers with contacts, as an XLSX sheet or a landscape A4 PDF table
// with a summary (the total debt, the total claim and what is left, in the
// main currency), saved under the app's documents/backup and handed to the
// share sheet, like the transaction exporter.
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../composables/use_main_currency.dart';
import '../../plugins/toast/toast.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/js_values.dart';

typedef _Rec = Map<String, dynamic>;

const Map<String, String> _typeLabels = {
  'debt': 'بدهی',
  'claim': 'طلب',
  'expense': 'هزینه از حساب مخاطب',
  'income': 'درآمد به حساب مخاطب',
  'transfer': 'انتقال',
};

const List<String> debtExportHeaders = ['توضیحات', 'تاریخ', 'واحد پولی', 'مبلغ', 'طرف حساب', 'نوع', 'ردیف'];

typedef DebtExportSummary = ({num totalDebt, num totalClaim, num balance, String status, String currencyName});

class DebtExporter {
  DebtExporter(this.mainCurrency);

  final MainCurrency mainCurrency;

  num normalizeAmount(Object? amount) {
    final parsed = jsNumber(jsTruthy(amount) ? amount : 0);
    return parsed.isFinite ? parsed : 0;
  }

  String normalizeType(Object? type) => _typeLabels[type] ?? (jsTruthy(type) ? '$type' : '');

  Map? _raw(_Rec item, String side) => (item['raw'] as Map?)?[side] as Map?;

  String getTypeExpression(_Rec item) {
    if (item['itemType'] != 'transaction' || item['type'] != 'transfer') return normalizeType(item['type']);
    final resourceId = _raw(item, 'resource')?['id'];
    final destinationId = _raw(item, 'destination')?['id'];
    final contactId = item['contactId'];
    final contactName = '${item['contactName'] ?? ''}';
    if (jsTruthy(contactId) && resourceId == contactId) return 'دریافتی از $contactName - بدهی';
    if (jsTruthy(contactId) && destinationId == contactId) return 'پرداختی به $contactName - طلب';
    return normalizeType(item['type']);
  }

  String getDateExpression(_Rec item) {
    final rawDate = '${item['dateLabel'] ?? ''}';
    if (rawDate.isEmpty) return '';
    if (item['itemType'] == 'debt') return 'سررسید در $rawDate';
    return rawDate;
  }

  // toman and rial in the main unit of the two, like everywhere in the app
  ({num amount, String currency}) getShownAmount(_Rec item) {
    final shown = mainCurrency.toMainUnit(normalizeAmount(item['amount']).abs(), getSummaryCurrency(item));
    final amount = jsNumber(jsTruthy(shown.amount) ? shown.amount : 0);
    return (amount: jsNum(jsRound((amount.isNaN ? 0 : amount) * 100) / 100), currency: '${shown.currency ?? ''}');
  }

  List<List<Object>> createRows(List<_Rec> items) => [
        for (final (index, item) in items.indexed)
          () {
            final shown = getShownAmount(item);
            return <Object>[
              '${item['description'] ?? ''}',
              getDateExpression(item),
              shown.currency,
              formatNumberWithCommas(jsNumberToString(shown.amount)),
              '${item['contactName'] ?? ''}',
              getTypeExpression(item),
              index + 1,
            ];
          }(),
      ];

  String? getItemDirection(_Rec item) {
    if (item['itemType'] == 'debt') return 'debt';
    if (item['itemType'] == 'transaction') {
      if (item['type'] == 'expense') return 'debt';
      if (item['type'] == 'income') return 'claim';
      if (item['type'] == 'transfer') {
        final contactId = item['contactId'];
        if (jsTruthy(contactId) && _raw(item, 'resource')?['id'] == contactId) return 'debt';
        if (jsTruthy(contactId) && _raw(item, 'destination')?['id'] == contactId) return 'claim';
      }
    }
    return null;
  }

  String getSummaryCurrency(_Rec item) {
    String first(List<Object?> values) {
      for (final v in values) {
        if (jsTruthy(v)) return '$v';
      }
      return '';
    }

    if (item['itemType'] == 'debt') return first([item['currency']]);
    if (item['itemType'] == 'transaction') {
      final resource = _raw(item, 'resource');
      final destination = _raw(item, 'destination');
      final contactId = item['contactId'];
      if (item['type'] == 'transfer') {
        if (jsTruthy(contactId) && resource?['id'] == contactId) {
          return first([destination?['currency'], item['currency'], resource?['currency']]);
        }
        if (jsTruthy(contactId) && destination?['id'] == contactId) {
          return first([resource?['currency'], item['currency'], destination?['currency']]);
        }
      }
      return first([item['currency'], resource?['currency'], destination?['currency']]);
    }
    return first([item['currency']]);
  }

  // Upstream, getItemDirection returns the item's own itemType ('debt') for
  // every debt record, so claims count as debt too; kept as it is.
  DebtExportSummary getSummary(List<_Rec> items) {
    num totalDebt = 0;
    num totalClaim = 0;
    for (final item in items) {
      final direction = getItemDirection(item);
      if (direction == null) continue; // skip items that aren't debt/claim
      final amount = normalizeAmount(item['amount']).abs();
      final converted = mainCurrency.convertToMainCurrency(amount, getSummaryCurrency(item));
      if (!converted.isFinite) continue;
      if (direction == 'debt') {
        totalDebt += converted;
      } else if (direction == 'claim') {
        totalClaim += converted;
      }
    }
    final balance = jsNum(totalClaim - totalDebt);
    final name = mainCurrency.mainCurrency?['name'];
    return (
      totalDebt: jsNum(totalDebt),
      totalClaim: jsNum(totalClaim),
      balance: balance.abs(),
      status: balance > 0 ? 'طلبکار' : balance < 0 ? 'بدهکار' : 'تسویه شده',
      currencyName: jsTruthy(name) ? '$name' : 'تومان',
    );
  }

  String _money(num value) => formatNumberWithCommas(jsNumberToString(value));

  String _totals(DebtExportSummary s) =>
      'جمع بدهی: ${_money(s.totalDebt)} ${s.currencyName}     جمع طلب: ${_money(s.totalClaim)} ${s.currencyName}';

  CellValue _cell(Object value) => switch (value) {
        int v => IntCellValue(v),
        num v => DoubleCellValue(v.toDouble()),
        _ => TextCellValue('$value'),
      };

  List<int> createWorkbook(List<_Rec> items) {
    final summary = getSummary(items);
    final excel = Excel.createExcel();
    const sheetName = 'بدهی-طلب';
    excel.rename(excel.getDefaultSheet() ?? 'Sheet1', sheetName);
    final sheet = excel[sheetName];
    sheet.appendRow([TextCellValue('${_money(summary.balance)} ${summary.currencyName} ${summary.status}')]);
    sheet.appendRow([TextCellValue(_totals(summary))]);
    sheet.appendRow([TextCellValue('تعداد آیتم‌ها: ${items.length}')]);
    sheet.appendRow([]);
    sheet.appendRow([for (final h in debtExportHeaders) TextCellValue(h)]);
    for (final row in createRows(items)) {
      sheet.appendRow([for (final v in row) _cell(v)]);
    }
    for (final r in ['1', '2', '3']) {
      sheet.merge(CellIndex.indexByString('A$r'), CellIndex.indexByString('G$r'));
    }
    const widths = [35.0, 38.0, 15.0, 15.0, 20.0, 50.0, 8.0];
    for (var c = 0; c < widths.length; c++) {
      sheet.setColumnWidth(c, widths[c]);
    }
    return excel.encode()!;
  }

  Future<File> _save(String fullFileName, List<int> bytes) async {
    final sanitized = fullFileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/backup');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$sanitized');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _share(File file, String fullFileName) => SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        title: 'گزارش بدهی و طلب',
        text: 'فایل گزارش: $fullFileName',
      ));

  Future<void> exportToXLSX(List<_Rec> items, String filterDescription, {String fileName = 'گزارش-بدهی-طلب'}) async {
    try {
      final fullFileName = '$fileName - $filterDescription.xlsx';
      final file = await _save(fullFileName, createWorkbook(items));
      await _share(file, fullFileName);
      toast.success('فایل با موفقیت ایجاد شد.');
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error exporting debt XLSX'});
      toast.error('خطا در ایجاد فایل گزارش. لطفا دوباره تلاش کنید.');
      rethrow;
    }
  }

  // column widths in mm, like the autotable columnStyles
  static const List<double> _pdfWidths = [75, 38, 22, 35, 35, 60, 12];

  Future<List<int>> createPdf(List<_Rec> items) async {
    final summary = getSummary(items);
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/iran-yekan-regular.ttf'));
    final doc = pw.Document();
    const mm = PdfPageFormat.mm;
    pw.Widget cell(String text, {PdfColor? color, PdfColor? background}) => pw.Container(
          color: background,
          padding: const pw.EdgeInsets.all(2 * mm),
          alignment: pw.Alignment.centerRight,
          child: pw.Text(text,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 9, color: color ?? PdfColor.fromInt(0xFF0F0F0F))),
        );
    pw.Widget centered(String text, double size, int color) => pw.Center(
          child: pw.Text(text,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: size, color: PdfColor.fromInt(color))),
        );

    final rows = createRows(items);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(10 * mm),
      build: (context) => [
        centered('مجموعا ${_money(summary.balance)} ${summary.currencyName} ${summary.status}', 12, 0xFF1E1E1E),
        pw.SizedBox(height: 2 * mm),
        centered(_totals(summary), 10, 0xFF5A5A5A),
        pw.SizedBox(height: 2 * mm),
        centered('تعداد آیتم‌ها: ${items.length}', 10, 0xFF5A5A5A),
        pw.SizedBox(height: 3 * mm),
        pw.Table(
          columnWidths: {for (var c = 0; c < _pdfWidths.length; c++) c: pw.FixedColumnWidth(_pdfWidths[c] * mm)},
          children: [
            pw.TableRow(children: [
              for (final h in debtExportHeaders) cell(h, color: PdfColors.white, background: PdfColor.fromInt(0xFF428BCA)),
            ]),
            for (var r = 0; r < rows.length; r++)
              pw.TableRow(children: [
                for (final v in rows[r]) cell('$v', background: r.isOdd ? PdfColor.fromInt(0xFFE4E8E8) : null),
              ]),
          ],
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> exportToPDF(List<_Rec> items, String filterDescription, {String fileName = 'گزارش-بدهی-طلب'}) async {
    try {
      final fullFileName = '$fileName - $filterDescription.pdf';
      final file = await _save(fullFileName, await createPdf(items));
      await _share(file, fullFileName);
      toast.success('فایل PDF با موفقیت ایجاد شد.');
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error exporting debt PDF'});
      toast.error('خطا در ایجاد فایل PDF. لطفا دوباره تلاش کنید.');
      rethrow;
    }
  }
}
