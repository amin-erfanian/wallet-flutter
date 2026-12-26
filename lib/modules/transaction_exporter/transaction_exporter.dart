// Port of modules/transaction-exporter/index.js: the transactions as an XLSX
// sheet or a landscape A4 PDF table (amounts in the main currency), saved
// under the app's documents/backup and handed to the share sheet; and
// reading the import template back (restoreFromXLSX).
// xlsx → excel, jsPDF + autotable → pdf (IranYekan embedded), Capacitor
// Filesystem + Share → path_provider + share_plus.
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

const Map<String, String> _types = {'expense': 'خرج', 'income': 'درآمد', 'transfer': 'انتقال'};

const List<String> exportXlsxHeaders = [
  'توضیحات',
  'مانده بعد از تراکنش',
  'مقصد',
  'منبع',
  'واحد پولی',
  'مبلغ',
  'کارمزد',
  'دسته‌بندی',
  'نوع تراکنش',
  'تاریخ',
  'ردیف',
];

const List<String> importXlsxHeaders = [
  'ردیف',
  'تاریخ',
  'نوع تراکنش',
  'دسته‌بندی',
  'زیر دسته',
  'مبلغ',
  'واحد پولی',
  'کارمزد',
  'منبع',
  'مقصد',
  'مانده بعد از تراکنش',
  'توضیحات',
];

class TransactionExporter {
  TransactionExporter(this.mainCurrency);

  final MainCurrency mainCurrency;

  String transactionCurrencyName(_Rec tx) {
    // the unit it's stored in, the same as its wallet's
    if (jsTruthy(tx['currency'])) return '${tx['currency']}';
    final resource = tx['resource'] as Map?;
    final destination = tx['destination'] as Map?;
    final isContactSourceTransfer =
        tx['type'] == 'transfer' && (tx['resourceType'] == 'contact' || resource?['type'] == 'contact');
    String first(List<Object?> values) {
      for (final v in values) {
        if (jsTruthy(v)) return '$v';
      }
      return '';
    }

    if (isContactSourceTransfer) return first([destination?['currency'], resource?['currency']]);
    return first([resource?['currency'], destination?['currency']]);
  }

  /// convertToMainCurrency of a stored (maybe missing or comma-separated) value.
  num _inMain(Object? value, String currency) {
    final n = jsNumber(value is String ? removeCommas(value) : value);
    return mainCurrency.convertToMainCurrency(n.isNaN ? 0 : n, currency);
  }

  String _name(Object? party) => party is Map && party['name'] != null ? '${party['name']}' : '';

  List<Object> _row(_Rec tx, int index, {required bool formatted}) {
    final currency = transactionCurrencyName(tx);
    Object money(Object? v) => formatted ? formatNumberWithCommas(_inMain(v, currency)) : _inMain(v, currency);
    return [
      '${tx['description'] ?? ''}',
      money(tx['remainingResourceBalance']),
      _name(tx['destination']),
      _name(tx['resource']),
      '${mainCurrency.mainCurrency?['name'] ?? ''}',
      money(tx['amount']),
      money(tx['commissionAmount']),
      _name(tx['category']),
      _types[tx['type']] ?? 'undefined',
      '${tx['date']}',
      formatted ? '${index + 1}' : index + 1,
    ];
  }

  CellValue _cell(Object value) => switch (value) {
        int v => IntCellValue(v),
        num v => DoubleCellValue(v.toDouble()),
        _ => TextCellValue('$value'),
      };

  /// createWorkbook
  List<int> createWorkbook(List<_Rec> transactions, String filterDescription) {
    final excel = Excel.createExcel();
    const sheetName = 'تراکنش‌ها';
    excel.rename(excel.getDefaultSheet() ?? 'Sheet1', sheetName);
    final sheet = excel[sheetName];
    sheet.appendRow([TextCellValue('فیلترهای اعمال شده: $filterDescription')]);
    sheet.appendRow([TextCellValue('تعداد تراکنش‌ها: ${transactions.length}')]);
    sheet.appendRow([]);
    sheet.appendRow([]);
    sheet.appendRow([for (final h in exportXlsxHeaders) TextCellValue(h)]);
    for (var i = 0; i < transactions.length; i++) {
      sheet.appendRow([for (final v in _row(transactions[i], i, formatted: false)) _cell(v)]);
    }
    // Merge the title cells (A1:K1, A2:K2)
    sheet.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('K1'));
    sheet.merge(CellIndex.indexByString('A2'), CellIndex.indexByString('K2'));
    const widths = [30.0, 15.0, 15.0, 15.0, 10.0, 15.0, 15.0, 20.0, 15.0, 15.0, 8.0];
    for (var c = 0; c < widths.length; c++) {
      sheet.setColumnWidth(c, widths[c]);
    }
    return excel.encode()!;
  }

  Future<File> _save(String fullFileName, List<int> bytes) async {
    // Sanitize filename for filesystem (remove special characters)
    final sanitized = fullFileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/backup');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$sanitized');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _share(File file, String fullFileName, String dialogTitle) => SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        title: dialogTitle,
        text: 'فایل پشتیبان گیری تراکنش‌ها: $fullFileName',
      ));

  Future<void> exportToXLSX(List<_Rec> transactions, String filterDescription, {String fileName = 'تراکنش‌ها'}) async {
    try {
      final fullFileName = '$fileName - $filterDescription.xlsx';
      final file = await _save(fullFileName, createWorkbook(transactions, filterDescription));
      await _share(file, fullFileName, 'اشتراک گذاری فایل پشتیبان');
      toast.success('فایل با موفقیت ایجاد شد.');
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error exporting XLSX'});
      toast.error('خطا در ایجاد فایل پشتیبان. لطفا دوباره تلاش کنید.');
      rethrow;
    }
  }

  static const List<String> _pdfHeaders = [
    'توضیحات',
    'مانده',
    'مقصد',
    'منبع',
    'واحد پولی',
    'مبلغ',
    'کارمزد',
    'دسته‌بندی',
    'نوع تراکنش',
    'تاریخ',
    'ردیف',
  ];

  // column widths in mm, like the autotable columnStyles
  static const List<double> _pdfWidths = [50, 30, 20, 20, 20, 30, 20, 30, 25, 20, 12];

  Future<List<int>> createPdf(List<_Rec> transactions, String filterDescription) async {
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

    final rows = [for (var i = 0; i < transactions.length; i++) _row(transactions[i], i, formatted: true)];
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(10 * mm),
      build: (context) => [
        pw.Center(
          child: pw.Text('فیلترهای اعمال شده: $filterDescription',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 12, color: PdfColor.fromInt(0xFF1E1E1E))),
        ),
        pw.SizedBox(height: 2 * mm),
        pw.Center(
          child: pw.Text('تعداد تراکنش‌ها: ${transactions.length}',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 10, color: PdfColor.fromInt(0xFF5A5A5A))),
        ),
        pw.SizedBox(height: 5 * mm),
        pw.Table(
          columnWidths: {for (var c = 0; c < _pdfWidths.length; c++) c: pw.FixedColumnWidth(_pdfWidths[c] * mm)},
          children: [
            pw.TableRow(children: [
              for (final h in _pdfHeaders) cell(h, color: PdfColors.white, background: PdfColor.fromInt(0xFF428BCA)),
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

  Future<void> exportToPDF(List<_Rec> transactions, String filterDescription, {String fileName = 'تراکنش‌ها'}) async {
    try {
      final fullFileName = '$fileName - $filterDescription.pdf';
      final file = await _save(fullFileName, await createPdf(transactions, filterDescription));
      await _share(file, fullFileName, 'اشتراک‌گذاری فایل پشتیبان');
      toast.success('فایل PDF با موفقیت ایجاد شد');
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error exporting PDF'});
      toast.error('خطا در ایجاد فایل PDF. لطفا دوباره تلاش کنید.');
      rethrow;
    }
  }

  static String normalizeName(Object? value) =>
      (value == null ? '' : '$value').trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  static num? parseNumber(Object? value) {
    if (value is num) return value;
    if (value is! String) return null;
    final normalized = value.replaceAll(',', '').trim();
    if (normalized.isEmpty) return null;
    final parsed = num.tryParse(normalized);
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  static Object? _cellValue(Data? data) => switch (data?.value) {
        null => null,
        IntCellValue v => v.value,
        DoubleCellValue v => v.value,
        BoolCellValue v => v.value,
        final CellValue v => v.toString(),
      };

  /// restoreFromXLSX: the rows under the import template's header, each with
  /// which side is a contact or a wallet (matched by name).
  static List<_Rec> restoreFromXLSX(
    List<int> bytes, {
    List<_Rec> contacts = const [],
    List<_Rec> resources = const [],
  }) {
    try {
      final excel = Excel.decodeBytes(bytes);
      if (excel.tables.isEmpty) throw const FormatException('هیچ شیتی در فایل یافت نشد');
      final sheet = excel.tables.values.first;
      // sheet_to_json(header: 1, blankrows: false)
      final rows = [
        for (final row in sheet.rows)
          if (row.any((d) => _cellValue(d) != null && '${_cellValue(d)}' != '')) [for (final d in row) _cellValue(d) ?? ''],
      ];
      final headerRowIndex = rows.indexWhere((row) {
        for (var i = 0; i < importXlsxHeaders.length; i++) {
          if (i >= row.length || row[i] != importXlsxHeaders[i]) return false;
        }
        return true;
      });
      if (headerRowIndex == -1) throw const FormatException('قالب فایل اکسل معتبر نیست');

      final contactNames = {for (final c in contacts) if (c['isDeleted'] != true) normalizeName(c['name'])};
      final resourceNames = {for (final r in resources) if (r['isDeleted'] != true) normalizeName(r['name'])};

      Object? at(List<Object?> row, int i) {
        final v = i < row.length ? row[i] : null;
        return v == '' ? null : v;
      }

      return [
        for (final row in rows.skip(headerRowIndex + 1))
          () {
            final resource = at(row, 8);
            final destination = at(row, 9);
            final resourceIsContact = contactNames.contains(normalizeName(resource));
            final destinationIsContact = contactNames.contains(normalizeName(destination));
            final resourceIsWallet = resourceNames.contains(normalizeName(resource));
            final destinationIsWallet = resourceNames.contains(normalizeName(destination));
            return <String, dynamic>{
              'row': at(row, 0),
              'date': at(row, 1),
              'type': at(row, 2),
              'category': at(row, 3),
              'subCategory': at(row, 4),
              'amount': at(row, 5),
              'currency': at(row, 6),
              'commissionAmount': at(row, 7),
              'resource': resource,
              'destination': destination,
              'remainingResourceBalance': at(row, 10),
              'description': at(row, 11),
              'resourceIsContact': resourceIsContact,
              'destinationIsContact': destinationIsContact,
              'resourceIsWallet': resourceIsWallet,
              'destinationIsWallet': destinationIsWallet,
              'hasOneContactEndpoint': resourceIsContact != destinationIsContact,
              'hasBothContactEndpoints': resourceIsContact && destinationIsContact,
              'hasAtLeastOneContactEndpoint': resourceIsContact || destinationIsContact,
              'hasWalletOnBothSides': resourceIsWallet && destinationIsWallet,
            };
          }(),
      ];
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error restoring XLSX'});
      rethrow;
    }
  }
}
