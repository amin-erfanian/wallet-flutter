// Port of components/general/bank-selection.vue: a full-height sheet listing
// the banks with a search (500ms debounce, Persian or English name).
// Single select closes with [bank] at once; [multiSelect] toggles banks (up
// to [selectionLimit]) and closes with them on تایید.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../constants/banks.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/bank_logo_utilities.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input.dart';

Future<List<Map<String, dynamic>>?> showBankSelection(
  BuildContext context, {
  List<Map<String, dynamic>> selectedBanks = const [],
  bool multiSelect = false,
  int? selectionLimit,
}) {
  return showPoolatoSheet<List<Map<String, dynamic>>>(
    context,
    size: const SheetSize.full(),
    title: 'انتخاب بانک',
    builder: (_) => BankSelection(
      selectedBanks: selectedBanks,
      multiSelect: multiSelect,
      selectionLimit: selectionLimit,
    ),
  );
}

class BankSelection extends StatefulWidget {
  const BankSelection({super.key, this.selectedBanks = const [], this.multiSelect = false, this.selectionLimit});

  final List<Map<String, dynamic>> selectedBanks;
  final bool multiSelect;
  final int? selectionLimit;

  @override
  State<BankSelection> createState() => _BankSelectionState();
}

class _BankSelectionState extends State<BankSelection> {
  late final List<Object?> _selectedBankKeys = [for (final b in widget.selectedBanks) b['key']];
  List<Map<String, dynamic>> _searchedBanks = [for (final b in BANKS) b];
  String _searchTerm = '';
  Timer? _debounce;

  bool _isBankSelected(Object? key) => _selectedBankKeys.contains(key);

  void _handleBankClick(Map<String, dynamic> bank) {
    if (!widget.multiSelect) {
      Navigator.of(context).pop([bank]);
      return;
    }
    setState(() {
      final index = _selectedBankKeys.indexOf(bank['key']);
      if (index > -1) {
        _selectedBankKeys.removeAt(index);
      } else if (widget.selectionLimit == null || _selectedBankKeys.length < widget.selectionLimit!) {
        _selectedBankKeys.add(bank['key']);
      }
    });
  }

  void _confirmSelection() {
    if (_selectedBankKeys.isEmpty) return;
    Navigator.of(context).pop([
      for (final bank in BANKS)
        if (_selectedBankKeys.contains(bank['key'])) bank,
    ]);
  }

  void _onSearch(String query) {
    setState(() => _searchTerm = query);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _searchedBanks = [
          for (final bank in BANKS)
            if ('${bank['nameFA']}'.contains(query) || '${bank['nameEN']}'.contains(query)) bank,
        ];
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(8)),
            child: Container(
              padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
              decoration: BoxDecoration(
                border: Border.all(color: p.border10),
                borderRadius: BorderRadius.circular(space(4)),
              ),
              child: BaseTextInput(
                key: const ValueKey('input-search'),
                placeholder: 'جستجو',
                prependIcon: 'search',
                value: _searchTerm,
                onChanged: _onSearch,
              ),
            ),
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: _searchedBanks.length,
                separatorBuilder: (_, _) => SizedBox(height: space(2)),
                itemBuilder: (context, index) => _item(p, _searchedBanks[index]),
              ),
            ),
          ),
          if (widget.multiSelect)
            Padding(
              padding: EdgeInsets.fromLTRB(space(6), space(4), space(6), space(8)),
              child: BaseButton(
                isBlock: true,
                disabled: _selectedBankKeys.isEmpty,
                onPressed: _confirmSelection,
                child: const Text('تایید'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _item(PoolatoColors p, Map<String, dynamic> bank) {
    final selected = _isBankSelected(bank['key']);
    return GestureDetector(
      key: ValueKey('bank-${bank['key']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _handleBankClick(bank),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(6)),
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          border: Border.all(width: 2, color: selected ? p.secondary : const Color(0x00000000)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: p['bank-icon-background']),
                    // a few banks have no logo file yet: show a card instead
                    child: BaseIcon(
                      getBankLogoIcon(bank).isNotEmpty ? getBankLogoIcon(bank) : 'credit-card',
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${bank['nameFA']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: space(8)),
            if (!widget.multiSelect) BaseIcon('arrow-left', size: 20, color: p['icon-muted']),
            if (widget.multiSelect && selected)
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.secondary),
                child: const BaseIcon('tick', size: 16, color: Color(0xFFFAFAFA)),
              ),
          ],
        ),
      ),
    );
  }
}
