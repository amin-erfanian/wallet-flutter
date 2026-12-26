// Port of views/tools/debt/exporter.vue: the debts and claims, and the
// transfers with contacts (all of them, or the picked ones), as an Excel or
// PDF file, newest first.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/general/contact_chip.dart';
import '../../../components/general/contact_selection.dart';
import '../../../composables/use_main_currency.dart';
import '../../../modules/debt_exporter/debt_exporter.dart';
import '../../../stores/contacts/contacts_notifier.dart';
import '../../../stores/debt/debt_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/js_array.dart';
import '../../../utilities/js_values.dart';

typedef _Rec = Map<String, dynamic>;

Future<void> showDebtExporter(BuildContext context) => showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => const DebtExporterSheet(),
    );

/// The rows of the export: [contacts]' debt records and transactions with
/// them (every active contact's when [selected] is empty), newest first.
List<_Rec> debtExportItems({
  required List<_Rec> contacts,
  required List<_Rec> debts,
  required List<_Rec> transactionList,
  List<_Rec> selected = const [],
}) {
  final activeContacts = [for (final c in contacts) if (c['isDeleted'] != true) c];
  final activeContactIds = {for (final c in activeContacts) c['id']};
  final selectedContactIds = {for (final c in selected) if (c['isDeleted'] != true) c['id']};
  final hasSelectedContacts = selectedContactIds.isNotEmpty;
  _Rec? findContact(Object? id) {
    for (final c in activeContacts) {
      if (c['id'] == id) return c;
    }
    return null;
  }

  final debtItems = [
    for (final (index, debt) in debts
        .where((d) => d['isDeleted'] != true)
        .where((d) => activeContactIds.contains(d['contact']))
        .where((d) => !hasSelectedContacts || selectedContactIds.contains(d['contact']))
        .indexed)
      <String, dynamic>{
        'key': 'debt-${jsTruthy(debt['id']) ? debt['id'] : index}',
        'itemType': 'debt',
        'type': debt['type'],
        'amount': jsTruthy(debt['amount']) ? debt['amount'] : 0,
        'currency': jsTruthy(debt['currency']) ? debt['currency'] : '',
        'description': jsTruthy(debt['description']) ? debt['description'] : '',
        'dateLabel': jsTruthy(debt['due']) ? debt['due'] : '',
        'contactId': jsTruthy(debt['contact']) ? debt['contact'] : '',
        'contactName': findContact(debt['contact'])?['name'] ?? '',
        'raw': debt,
      },
  ];

  final transactionItems = [
    for (final (index, transaction) in transactionList.where((t) {
      final resourceId = (t['resource'] as Map?)?['id'];
      final destinationId = (t['destination'] as Map?)?['id'];
      final ids = hasSelectedContacts ? selectedContactIds : activeContactIds;
      return ids.contains(resourceId) || ids.contains(destinationId);
    }).indexed)
      () {
        final resourceId = (transaction['resource'] as Map?)?['id'];
        final destinationId = (transaction['destination'] as Map?)?['id'];
        Object? selectedId;
        if (hasSelectedContacts) {
          if (selectedContactIds.contains(resourceId)) {
            selectedId = resourceId;
          } else if (selectedContactIds.contains(destinationId)) {
            selectedId = destinationId;
          }
        } else if (findContact(resourceId) != null) {
          selectedId = resourceId;
        } else if (findContact(destinationId) != null) {
          selectedId = destinationId;
        }
        final contact = findContact(selectedId);
        return <String, dynamic>{
          'key':
              'transaction-${jsTruthy(transaction['id']) ? transaction['id'] : jsTruthy(transaction['createdAt']) ? transaction['createdAt'] : index}',
          'itemType': 'transaction',
          'type': transaction['type'],
          'amount': jsTruthy(transaction['amount']) ? transaction['amount'] : 0,
          'currency': jsTruthy(transaction['currency'])
              ? transaction['currency']
              : ((transaction['resource'] as Map?)?['currency'] ?? ''),
          'description': jsTruthy(transaction['description']) ? transaction['description'] : '',
          'dateLabel': jsTruthy(transaction['date']) ? transaction['date'] : '',
          'contactId': contact?['id'] ?? '',
          'contactName': contact?['name'] ?? '',
          'raw': transaction,
        };
      }(),
  ];

  // an undated row compares as NaN upstream, which keeps its place
  int? comparable(_Rec item) {
    try {
      return jalaaliDateToComparable('${item['dateLabel']}');
    } catch (_) {
      return null;
    }
  }

  return jsSorted([...debtItems, ...transactionItems], (a, b) {
    final x = comparable(a), y = comparable(b);
    if (x == null || y == null) return 0;
    return (y - x).sign;
  });
}

class DebtExporterSheet extends ConsumerStatefulWidget {
  const DebtExporterSheet({super.key});

  @override
  ConsumerState<DebtExporterSheet> createState() => _DebtExporterSheetState();
}

class _DebtExporterSheetState extends ConsumerState<DebtExporterSheet> {
  static const List<TabItem> _outputTabs = [
    (key: 'excel', label: 'اکسل (XLSX)'),
    (key: 'pdf', label: 'پی‌دی‌اف (PDF)'),
  ];

  String _selectedOutput = 'excel';
  List<_Rec> _contacts = const [];
  bool _isExporting = false;

  Future<void> _getExport(List<_Rec> items) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      // already newest first
      final contactFilter = _contacts.isNotEmpty ? _contacts.map((c) => c['name']).join('، ') : 'همه';
      final filterDescription = 'طرف حساب‌ها: $contactFilter';
      final exporter = DebtExporter(ref.read(mainCurrencyProvider));
      if (_selectedOutput == 'excel') {
        await exporter.exportToXLSX(items, filterDescription);
      } else {
        await exporter.exportToPDF(items, filterDescription);
      }
    } catch (error) {
      debugPrint('Debt export failed: $error');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _openContactSelection() async {
    final picked = await showContactSelection(
      context,
      title: 'انتخاب طرف حساب',
      multiSelect: true,
      selectedContacts: _contacts,
    );
    if (picked != null && mounted) setState(() => _contacts = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final small = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final items = debtExportItems(
      contacts: ref.watch(contactsProvider.select((s) => s.contacts)),
      debts: ref.watch(debtProvider.select((s) => s.debts)),
      transactionList: ref.watch(transactionProvider.select((s) => s.transactionList)),
      selected: _contacts,
    );
    Widget label(String text) => Padding(
          padding: EdgeInsets.symmetric(horizontal: space(1)),
          child: Text(text, style: small),
        );

    // the debts and claims, and the transfers with contacts, as a file
    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(3), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('خروجی بدهی و طلب', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(1)),
          Text('از بدهی‌ها، طلب‌ها و پرداخت‌ها و دریافت‌ها با مخاطبان، فایل اکسل یا PDF بگیر.', style: small),
          SizedBox(height: space(4)),
          label('طرف حساب‌ها'),
          SizedBox(height: space(1.5)),
          GestureDetector(
            key: const ValueKey('debt-export-contacts'),
            onTap: _openContactSelection,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
              decoration: BoxDecoration(
                border: Border.all(color: p['surface-outline-variant']),
                borderRadius: BorderRadius.circular(Radii.r3x),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _contacts.isNotEmpty
                        ? Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [for (final c in _contacts) ContactChip(key: ValueKey(c['id']), contact: c)],
                          )
                        : Text('همه مخاطبان', style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text'])),
                  ),
                  SizedBox(width: space(2)),
                  // the contact list opens to the side
                  BaseIcon('chevron-left', size: 16, color: p.onSurface),
                ],
              ),
            ),
          ),
          SizedBox(height: space(4)),
          label('قالب فایل'),
          SizedBox(height: space(1.5)),
          BaseTabSwitcher(
            key: const ValueKey('debt-export-format'),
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
                Expanded(child: Text('تعداد ردیف‌های خروجی', style: small)),
                SizedBox(width: space(3)),
                Text('${items.length}',
                    key: const ValueKey('debt-export-count'),
                    style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          BaseButton(
            key: const ValueKey('debt-export-submit'),
            isBlock: true,
            isLoading: _isExporting,
            disabled: items.isEmpty,
            onPressed: () => _getExport(items),
            child: const Text('دریافت فایل'),
          ),
        ],
      ),
    );
  }
}
