// Port of views/tools/import-tx/import-tx.vue: importing transactions from
// the Excel template. Shares the template; reads a picked file
// (restoreFromXLSX) and checks every row (amount, currency, type, category,
// wallet / contact sides, date, commission, balance, description); imports
// the acceptable ones (missing categories and sub categories are created),
// then offers a مغایرت‌گیری for wallets whose newest imported row carries a
// bank balance that differs from the derived one.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/currencies.dart';
import '../../../index_db/simple_stores.dart';
import '../../../modules/balance_ledger/balance_ledger.dart' show roundBalance, sortNewestFirst;
import '../../../modules/transaction_exporter/transaction_exporter.dart';
import '../../../plugins/toast/toast.dart';
import '../../../stores/category/category_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/transaction_currency_utilities.dart' show isRialOrToman;
import 'tx_bottom_sheet.dart';

typedef _Rec = Map<String, dynamic>;

const _Rec _transferCategory = {'name': 'انتقال', 'icon': 'transfer', 'color': 'basil', 'id': 'transfer', 'type': 'transfer'};

String _normalizeName(Object? value) => TransactionExporter.normalizeName(value);

String _normalizeTypeToken(Object? value) => _normalizeName(value).replaceAll(RegExp('[\\s‌]'), '');

/// normalizeAmount: a finite number, else null (blank → null).
num? _normalizeAmount(Object? value) {
  if (value == null) return null;
  final normalized = removeCommas(value)?.trim();
  if (normalized == null || normalized.isEmpty) return null;
  final parsed = jsNumber(normalized);
  return parsed.isFinite ? jsNum(parsed) : null;
}

const Map<String, String> _typeMap = {
  'انتقال': 'transfer',
  'expense': 'expense',
  'هزینه': 'expense',
  'خرج': 'expense',
  'income': 'income',
  'درآمد': 'income',
  'درامد': 'income',
  'در آمد': 'income',
  'دخل': 'income',
  'transfer': 'transfer',
  'جیببهجیب': 'transfer',
  'جابجایی': 'transfer',
};

String? _normalizeType(Object? type) => jsTruthy(type) ? _typeMap[_normalizeTypeToken(type).trim()] : null;

const Set<String> _transferTypeAliases = {'transfer', 'جیببهجیب', 'انتقال', 'جابجایی'};

bool _isTransferCategory(Object? value) => _transferTypeAliases.contains(_normalizeTypeToken(value));

/// normalizeDate: 'yyyy/m/d' with a valid month and day, unpadded; else null.
String? _normalizeDate(Object? value) {
  final match = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$').firstMatch('${value ?? ''}'.trim());
  if (match == null) return null;
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return '${match[1]}/$month/$day';
}

String _str(Object? v) => '${v ?? ''}'.trim();

/// readTransactions: each raw row checked and resolved against the
/// categories, wallets and contacts; `cause` lists what's wrong.
List<_Rec> checkImportRows(List<_Rec> rawTransactions,
    {required List<_Rec> resources, required List<_Rec> contacts, MainCurrency? main}) {
  final resourceMapper = {for (final r in resources) if (r['isDeleted'] != true) _normalizeName(r['name']): r};
  final contactMapper = {for (final c in contacts) if (c['isDeleted'] != true) _normalizeName(c['name']): c};

  return [
    for (final tx in rawTransactions)
      () {
        final causes = <String>[];

        final amountRaw = _str(tx['amount']);
        final amount = _normalizeAmount(tx['amount']);
        if (amountRaw.isEmpty) {
          causes.add('amount_missing');
        } else if (amount == null) {
          causes.add('amount_invalid');
        } else if (amount <= 0) {
          causes.add('amount_non_positive');
        }

        final currency = _str(tx['currency']);
        if (currency.isNotEmpty && !currencies.any((c) => c['name'] == currency)) causes.add('currency_invalid');

        final resourceRaw = _str(tx['resource']);
        final matchedResourceContact = resourceRaw.isNotEmpty ? contactMapper[_normalizeName(tx['resource'])] : null;
        final matchedResourceWallet = resourceMapper[_normalizeName(tx['resource'])];
        final matchedResource = matchedResourceContact ?? matchedResourceWallet;
        if (resourceRaw.isEmpty) {
          causes.add('resource_missing');
        } else if (matchedResource == null) {
          causes.add('resource_not_found');
        }

        final destinationRaw = _str(tx['destination']);
        final matchedDestinationWallet = destinationRaw.isNotEmpty ? resourceMapper[_normalizeName(tx['destination'])] : null;
        final matchedDestinationContact = destinationRaw.isNotEmpty ? contactMapper[_normalizeName(tx['destination'])] : null;
        final matchedDestination = matchedDestinationContact ?? matchedDestinationWallet;
        if (destinationRaw.isNotEmpty && matchedDestination == null) causes.add('destination_not_found');

        final dateRaw = _str(tx['date']);
        final date = _normalizeDate(tx['date']);
        if (dateRaw.isEmpty) {
          causes.add('date_missing');
        } else if (date == null) {
          causes.add('date_invalid');
        }

        final commissionAmount = _normalizeAmount(tx['commissionAmount']);
        if (_str(tx['commissionAmount']).isNotEmpty && commissionAmount == null) causes.add('commission_invalid');

        final remainingResourceBalance = _normalizeAmount(tx['remainingResourceBalance']);
        if (_str(tx['remainingResourceBalance']).isNotEmpty && remainingResourceBalance == null) {
          causes.add('remaining_balance_invalid');
        }

        final description = '${tx['description'] ?? ''}';
        if (description.length > 500) causes.add('description_too_long');

        // Boolean(tx.resourceIsContact ?? matchedResourceContact)
        final hasResourceContact =
            tx['resourceIsContact'] is bool ? tx['resourceIsContact'] as bool : matchedResourceContact != null;
        final hasDestinationContact =
            tx['destinationIsContact'] is bool ? tx['destinationIsContact'] as bool : matchedDestinationContact != null;
        final hasOneContactEndpoint =
            tx['hasOneContactEndpoint'] is bool ? tx['hasOneContactEndpoint'] as bool : hasResourceContact != hasDestinationContact;
        final hasBothContactEndpoints = tx['hasBothContactEndpoints'] is bool
            ? tx['hasBothContactEndpoints'] as bool
            : hasResourceContact && hasDestinationContact;

        final isContactTransferCandidate = hasOneContactEndpoint || hasBothContactEndpoints;
        if (isContactTransferCandidate && !hasOneContactEndpoint) causes.add('transfer_contact_endpoints_invalid');
        if (isContactTransferCandidate && matchedResource == null && matchedDestination == null) {
          causes.add('transfer_contact_endpoints_invalid');
        }

        if (hasResourceContact && matchedDestination == null && currency.isEmpty) causes.add('currency_required');

        final typeRaw = _str(tx['type']);
        final transactionType = matchedResource != null && matchedDestination != null ? 'transfer' : _normalizeType(tx['type']);
        if (transactionType == null) causes.add(typeRaw.isEmpty ? 'type_missing' : 'type_invalid');

        final categoryRaw = _str(tx['category']);
        if (transactionType != 'transfer' && categoryRaw.isEmpty) causes.add('category_missing');
        final subCategoryRaw = _str(tx['subCategory']);

        final category = transactionType == 'transfer' || _isTransferCategory(categoryRaw)
            ? _transferCategory
            : {'name': categoryRaw.isNotEmpty ? categoryRaw : '-', 'icon': 'miscellaneous', 'color': 'silver'};
        final subCategory =
            subCategoryRaw.isNotEmpty ? {'name': subCategoryRaw, 'icon': 'miscellaneous', 'color': 'silver'} : null;

        final _Rec resource = matchedResourceContact != null
            ? {...matchedResourceContact, 'type': 'contact'}
            : matchedResourceWallet ?? {'name': resourceRaw.isNotEmpty ? resourceRaw : '-'};
        final _Rec? destination = transactionType != 'transfer'
            ? null
            : matchedDestinationContact != null
                ? {...matchedDestinationContact, 'type': 'contact'}
                : matchedDestinationWallet ?? {'name': destinationRaw.isNotEmpty ? destinationRaw : '-'};

        if (transactionType == 'transfer' && (resource['id'] == null || destination?['id'] == null)) {
          causes.add('transfer_contact_not_found');
        }

        final transactionCurrency = matchedResourceWallet != null
            ? matchedResourceWallet['currency']
            : matchedDestinationWallet != null
                ? matchedDestinationWallet['currency']
                : currency;

        // toman and rial are one money: an amount written in the other unit than
        // its wallet's (exports are in the main one, also with no currency) is
        // saved converted into the wallet's
        final writtenUnit = currency.isNotEmpty ? currency : main?.mainCurrency?['name'];
        Object? toWalletUnit(Object? value) => value is! num ||
                main == null ||
                writtenUnit == transactionCurrency ||
                !isRialOrToman(writtenUnit) ||
                !isRialOrToman(transactionCurrency)
            ? value
            : roundBalance(main.convertToCurrency(value, writtenUnit, transactionCurrency));

        return <String, dynamic>{
          ...tx,
          'amount': toWalletUnit(amount),
          'currency': transactionCurrency,
          'type': transactionType,
          'date': dateRaw,
          'destination': destination,
          'commissionAmount': toWalletUnit(commissionAmount),
          'remainingResourceBalance': remainingResourceBalance,
          'description': description,
          'category': category,
          'subCategory': subCategory,
          'resource': resource,
          'cause': causes,
        };
      }(),
  ];
}

class ImportTxView extends ConsumerStatefulWidget {
  const ImportTxView({super.key});

  @override
  ConsumerState<ImportTxView> createState() => _ImportTxViewState();
}

class _ImportTxViewState extends ConsumerState<ImportTxView> {
  List<_Rec> _resources = const [];
  List<_Rec> _contacts = const [];
  List<_Rec> _rawTransactions = const [];
  bool _isLoading = false;
  bool _isLoadingComplete = false;

  // name-parentId → category, grown as missing ones are created
  final Map<String, _Rec> _categoryMapper = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final categories = [for (final c in await idbGetCategories()) if (c['isDeleted'] != true) c];
      final resources = [for (final r in await idbGetResources()) if (r['isDeleted'] != true) r];
      final contacts = [for (final c in await idbGetContacts()) if (c['isDeleted'] != true) c];
      if (!mounted) return;
      setState(() {
        _resources = resources;
        _contacts = contacts;
        _categoryMapper
          ..clear()
          ..addAll({
            for (final c in categories)
              '${_normalizeName(c['name'])}-${jsTruthy(c['parentId']) ? c['parentId'] : 'none'}': c,
          });
      });
    });
  }

  List<_Rec> get _readTransactions => checkImportRows(_rawTransactions,
      resources: _resources, contacts: _contacts, main: ref.read(mainCurrencyProvider));

  Future<void> _downloadTemplate() async {
    const fileName = 'قالب بازیابی تراکنش.xlsx';
    try {
      final bytes = await rootBundle.load('assets/templates/transaction-template.xlsx');
      final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/backup');
      await dir.create(recursive: true);
      final file = File('${dir.path}/${fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')}');
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        title: 'اشتراک‌گذاری قالب اکسل',
        text: 'فایل قالب بازیابی تراکنش: $fileName',
      ));
      toast.success('فایل قالب با موفقیت ایجاد شد');
    } catch (error) {
      debugPrint('Failed to download template: $error');
      toast.error('خطا در دریافت فایل قالب. لطفا دوباره تلاش کنید.');
    }
  }

  Future<void> _openRestoreFilePicker() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls'],
      withData: true,
    );
    final bytes = result?.files.firstOrNull?.bytes;
    if (bytes == null) return;
    try {
      final parsed = TransactionExporter.restoreFromXLSX(bytes, contacts: _contacts, resources: _resources);
      setState(() => _rawTransactions = parsed);
      toast.success('تراکنش ها از فایل خوانده شدند');
    } catch (error) {
      toast.error(error is FormatException ? error.message : 'خطا در خواندن فایل اکسل');
    }
  }

  void _openBottomSheet(String sheetType, List<_Rec> read, List<_Rec> accepted, List<_Rec> problematic) {
    const titles = {
      'read': 'تراکنش‌های خوانده شده',
      'accepted': 'تراکنش‌های قابل ثبت',
      'problematic': 'تراکنش‌های دارای مشکل',
    };
    final list = switch (sheetType) {
      'accepted' => accepted,
      'problematic' => problematic,
      _ => read,
    };
    if (list.isEmpty) return;
    showTxBottomSheet(context, title: titles[sheetType]!, transactions: list);
  }

  /// getCategoryId: the matching head (and sub) category, created when missing.
  Future<String> _getCategoryId(_Rec transaction) async {
    final category = transaction['category'] as Map;
    final subCategory = transaction['subCategory'] as Map?;
    final type = transaction['type'];
    if (type == 'transfer' || category['id'] == 'transfer') return 'transfer';

    final store = ref.read(categoryProvider.notifier);
    var parent = _categoryMapper['${_normalizeName(category['name'])}-none'];
    if (parent == null) {
      parent = await store.addCategory({'name': category['name'], 'type': type, 'icon': 'miscellaneous', 'color': 'honeydew'});
      _categoryMapper['${_normalizeName(parent['name'])}-none'] = parent;
    }
    if (subCategory == null) return '${parent['id']}';

    var sub = _categoryMapper['${_normalizeName(subCategory['name'])}-${parent['id']}'];
    if (sub == null) {
      sub = await store.addCategory({
        'name': subCategory['name'],
        'parentId': parent['id'],
        'type': type,
        'icon': 'miscellaneous',
        'color': 'honeydew',
      });
      _categoryMapper['${_normalizeName(sub['name'])}-${parent['id']}'] = sub;
    }
    return '${sub['id']}';
  }

  Future<void> _confirmImport(List<_Rec> accepted) async {
    if (accepted.isEmpty || _isLoading) return;
    setState(() => _isLoading = true);

    final transactionsToImport = <_Rec>[];
    try {
      for (final tx in accepted) {
        final categoryId = await _getCategoryId(tx);
        final isTransfer = tx['type'] == 'transfer';
        final resource = tx['resource'] as Map?;
        final destination = tx['destination'] as Map?;
        transactionsToImport.add({
          'type': tx['type'],
          'amount': tx['amount'],
          'currency': tx['currency'],
          'category': categoryId,
          'resource': isTransfer ? {'id': resource?['id']} : resource?['id'],
          'resourceType': resource?['type'] == 'contact' ? 'contact' : 'wallet',
          if (isTransfer) 'destination': {'id': destination?['id']},
          'destinationType': isTransfer ? (destination?['type'] == 'contact' ? 'contact' : 'wallet') : null,
          'date': tx['date'],
          'description': tx['description'],
          'hasCommission': jsTruthy(tx['commissionAmount']),
          'commissionAmount': jsTruthy(tx['commissionAmount']) ? '${tx['commissionAmount']}' : '',
          'remainingResourceBalance': tx['remainingResourceBalance'],
        });
      }

      final store = ref.read(transactionProvider.notifier);
      final nonTransfer = [for (final t in transactionsToImport) if (t['type'] != 'transfer') t];
      final transfers = [for (final t in transactionsToImport) if (t['type'] == 'transfer') t];
      final imported = <({_Rec? transaction, Object? statementBalance})>[];
      if (nonTransfer.isNotEmpty) {
        final saved = await store.importTransactions(nonTransfer);
        for (var i = 0; i < saved.length; i++) {
          imported.add((transaction: saved[i], statementBalance: nonTransfer[i]['remainingResourceBalance']));
        }
      }
      for (final transfer in transfers) {
        final transaction = await store.makeTransfer(transfer);
        imported.add((transaction: transaction, statementBalance: transfer['remainingResourceBalance']));
      }

      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      toast.success('${transactionsToImport.length} تراکنش با موفقیت ثبت شد');
      if (!mounted) return;
      setState(() => _rawTransactions = const []);
      final adjustments = _getStatementAdjustments(imported);
      if (adjustments.isNotEmpty) await _offerAdjustments(adjustments);
    } catch (error) {
      toast.error(error is Exception ? '$error' : 'خطا در ثبت تراکنش‌ها');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  // Imported rows count in the wallet balance. When a file row carries the
  // bank's balance after it, the newest such row of each wallet tells whether
  // the derived balance matches the bank; a مغایرت‌گیری on its date fixes it
  // from there on, without touching earlier rows.
  List<({Object? walletId, Object? walletName, Object? currency, Object? date, num difference})> _getStatementAdjustments(
    List<({_Rec? transaction, Object? statementBalance})> imported,
  ) {
    final statementBalances = <Object?, num>{};
    for (final entry in imported) {
      final transaction = entry.transaction;
      final balance = entry.statementBalance;
      if (transaction == null || transaction['resourceType'] == 'contact' || balance == null || balance == '') continue;
      statementBalances[transaction['id']] = jsNumber(balance);
    }
    final withBalance = [
      for (final e in imported)
        if (e.transaction != null && statementBalances.containsKey(e.transaction!['id'])) e.transaction!,
    ];
    final newestPerWallet = <Object?, _Rec>{};
    for (final transaction in sortNewestFirst(withBalance)) {
      final walletId = (transaction['resource'] as Map?)?['id'];
      if (walletId != null && !newestPerWallet.containsKey(walletId)) newestPerWallet[walletId] = transaction;
    }
    final derived = ref.read(remainingBalanceProvider);
    return [
      for (final t in newestPerWallet.values)
        if (derived.has(t['id']))
          (
            walletId: (t['resource'] as Map)['id'],
            walletName: (t['resource'] as Map)['name'],
            currency: (t['resource'] as Map)['currency'],
            date: t['date'],
            difference: roundBalance(statementBalances[t['id']]! - (derived.get(t['id']) ?? 0)),
          ),
    ].where((a) => a.difference != 0).toList();
  }

  Future<void> _offerAdjustments(
    List<({Object? walletId, Object? walletName, Object? currency, Object? date, num difference})> adjustments,
  ) async {
    final differences = adjustments
        .map((a) => '${a.walletName}: ${a.difference > 0 ? 'افزایش' : 'کاهش'} '
            '${formatNumberWithCommas(a.difference.abs())} ${a.currency}')
        .join('، ');
    final store = ref.read(transactionProvider.notifier);
    await showConfirmationModal(
      context,
      title: 'مغایرت‌گیری با مانده بانک',
      hint: 'موجودی این کیف پول‌ها بعد از آخرین تراکنش فایل، با مانده‌ی ثبت‌شده '
          'در فایل یکی نیست ($differences). با تایید، اختلاف هر کدام به‌صورت '
          'یک تراکنش «مغایرت‌گیری» در همان تاریخ ثبت می‌شود.',
      confirmText: 'ثبت مغایرت‌گیری',
      cancelText: 'بیخیال',
      onConfirm: () async {
        try {
          for (final a in adjustments) {
            await store.addBalanceAdjustment(resourceId: '${a.walletId}', difference: a.difference, date: '${a.date}');
          }
          toast.success('مغایرت‌گیری ثبت شد');
        } catch (error) {
          toast.error('$error');
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final read = _readTransactions;
    final accepted = [for (final t in read) if ((t['cause'] as List).isEmpty) t];
    final problematic = [for (final t in read) if ((t['cause'] as List).isNotEmpty) t];
    final heading = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10);

    Widget summary(String key, String title, int count, {bool error = false}) {
      final color = error ? p.error : p.textOnMain10;
      return GestureDetector(
        key: ValueKey('import-summary-$key'),
        onTap: () => _openBottomSheet(key, read, accepted, problematic),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(7)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(3)),
            boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
          ),
          child: Row(
            children: [
              Text(title, style: heading.copyWith(color: color)),
              SizedBox(width: space(1)),
              BaseIcon('arrow-left', size: 16, color: color),
              const Spacer(),
              Text('$count', key: ValueKey('import-count-$key'), style: heading.copyWith(color: color)),
            ],
          ),
        ),
      );
    }

    final gap = SizedBox(height: space(4));
    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'انتقال تراکنش‌ها به پولاتو', returnPath: '/tools/report'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(space(6), space(6), space(6), space(4)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('قالب فایل اکسل انتخابی باید مشابه قالب آماده شده باشد',
                                textAlign: TextAlign.center, style: heading),
                            Text('برای دریافت فایل روی دکمه زیر کلیک کنید', textAlign: TextAlign.center, style: heading),
                            gap,
                            BaseButton(
                              key: const ValueKey('import-template'),
                              isBlock: true,
                              onPressed: _downloadTemplate,
                              child: const Text('دریافت قالب اکسل'),
                            ),
                            gap,
                            Text(
                              'جهت بازیابی تراکنش‌ها از طریق فایل اکسل، لطفا فایل مورد نظر خودتون رو انتخاب و بارگذاری کنید',
                              textAlign: TextAlign.center,
                              style: heading,
                            ),
                            gap,
                            BaseButton(
                              key: const ValueKey('import-upload'),
                              isBlock: true,
                              backgroundColor: p.secondary,
                              onPressed: _openRestoreFilePicker,
                              child: const Text('بارگذاری فایل اکسل'),
                            ),
                            gap,
                            summary('read', 'کل تراکنش های خوانده شده', read.length),
                            gap,
                            summary('accepted', 'تراکنش‌های قابل ثبت', accepted.length),
                            gap,
                            summary('problematic', 'تراکنش‌های دارای مشکل', problematic.length, error: true),
                            gap,
                            const Spacer(),
                            BaseButton(
                              key: const ValueKey('import-confirm'),
                              isBlock: true,
                              disabled: accepted.isEmpty,
                              isLoading: _isLoading,
                              loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                              onPressed: () => _confirmImport(accepted),
                              child: Text('تایید و ثبت ${accepted.length} تراکنش'),
                            ),
                            SizedBox(height: space(2)),
                            Row(
                              children: [
                                BaseIcon('info', size: 16, color: p['warning']),
                                SizedBox(width: space(1)),
                                Expanded(
                                  child: Text(
                                    'تراکنش‌های ثبت‌شده در موجودی کیف پول حساب می‌شوند. اگر ستون مانده پر شده باشد، برای یکسان شدن موجودی با بانک، مغایرت‌گیری پیشنهاد می‌شود.',
                                    style: TextStyle(fontFamily: kFontFamily, fontSize: 10, color: p.textOnMain10),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
