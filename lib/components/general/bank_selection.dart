// Port of components/general/bank-selection.vue (2.0 restyle): a 95% sheet
// that picks a bank (or several, e.g. the checks filter), like the currency
// sheet: outlined rows with the logo, Persian + English names and a check.
// Search: 300ms debounce, Persian name or English name (any case).
// Single select closes with [bank] at once; [multiSelect] toggles banks (up
// to [selectionLimit]) and closes with them on تایید (n).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../constants/banks.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/bank_logo_utilities.dart';
import '../../utilities/js_values.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input_new.dart';

Future<List<Map<String, dynamic>>?> showBankSelection(
  BuildContext context, {
  List<Map<String, dynamic>> selectedBanks = const [],
  bool multiSelect = false,
  int? selectionLimit,
}) {
  return showPoolatoSheet<List<Map<String, dynamic>>>(
    context,
    size: const SheetSize.percent(95),
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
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

  void _onSearch(String value) {
    setState(() => _searchTerm = value);
    final query = value.trim();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() {
        _searchedBanks = [
          for (final bank in BANKS)
            if ('${bank['nameFA']}'.contains(query) ||
                '${bank['nameEN']}'.toLowerCase().contains(query.toLowerCase()))
              bank,
        ];
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Widget _bank(PoolatoColors p, Map<String, dynamic> bank) {
    final checked = _isBankSelected(bank['key']);
    final showCheck = widget.multiSelect || checked;
    return Semantics(
      button: true,
      toggled: widget.multiSelect ? checked : null,
      child: GestureDetector(
        key: ValueKey('bank-${bank['key']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _handleBankClick(bank),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          constraints: const BoxConstraints(minHeight: 56),
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
          decoration: BoxDecoration(
            color: checked ? p['primary-container'] : Colors.transparent,
            border: Border.all(color: checked ? p.primary : p['surface-outline-variant']),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p['bank-icon-background']),
                // a few banks have no logo file yet: show a card instead
                child: Builder(builder: (_) {
                  final logo = getBankLogoIcon(bank);
                  return logo != null && logo.isNotEmpty
                      ? BaseIcon(logo, size: 26)
                      : BaseIcon('credit-card', size: 26, color: p.onSurface);
                }),
              ),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${bank['nameFA']}', style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface)),
                    if (jsTruthy(bank['nameEN']))
                      Text(
                        '${bank['nameEN']}',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              if (showCheck) ...[
                SizedBox(width: space(3)),
                // multi-select: an empty circle until picked; single: shown on
                // the current bank only
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.ease,
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: checked ? p.primary : null,
                    border: Border.all(color: checked ? p.primary : p['surface-outline-variant'], width: 2),
                  ),
                  // --palette-on-primary isn't defined upstream, so the tick inherits on-surface
                  child: BaseIcon('tick', size: 14, color: checked ? p.onSurface : Colors.transparent),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final count = _selectedBankKeys.length;
    return Container(
      color: p.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.multiSelect ? 'انتخاب بانک‌ها' : 'انتخاب بانک',
                  style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
                ),
                SizedBox(height: space(4)),
                BaseTextInputNew(
                  name: 'search',
                  value: _searchTerm,
                  placeholder: 'جستجو در بانک‌ها',
                  prependIcon: 'search.outline',
                  clearable: true,
                  onChanged: _onSearch,
                ),
                SizedBox(height: space(4)),
              ],
            ),
          ),
          Expanded(
            child: _searchedBanks.isEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: space(6)),
                    child: Text(
                      'بانکی پیدا نشد',
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(space(5), 0, space(5), widget.multiSelect ? 0 : space(8)),
                    itemCount: _searchedBanks.length,
                    separatorBuilder: (_, _) => SizedBox(height: space(2)),
                    itemBuilder: (_, i) => _bank(p, _searchedBanks[i]),
                  ),
          ),
          if (widget.multiSelect)
            Container(
              color: p.surfaceContainer,
              padding: EdgeInsets.fromLTRB(space(5), space(3), space(5), space(8)),
              child: BaseButton(
                key: const ValueKey('banks-confirm'),
                isBlock: true,
                disabled: count == 0,
                onPressed: _confirmSelection,
                child: Text(count > 0 ? 'تایید ($count)' : 'تایید'),
              ),
            ),
        ],
      ),
    );
  }
}
