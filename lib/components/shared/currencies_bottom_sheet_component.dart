// Port of components/shared/currencies-bottom-sheet.component.vue.
// A 95% sheet: a search field (500ms debounce, matches the currency name) and
// the currencies as rows split by dividers. [mainOnly] lists only تومان/ریال
// (no search); [isBankResource] greys out (and ignores) the others.
// Picking one closes the sheet with it (every Vue parent closed it on
// `select:currency`).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../constants/currencies.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input_new.dart';

/// Opens the sheet; completes with the picked currency, or null.
Future<Map<String, dynamic>?> showCurrenciesBottomSheet(
  BuildContext context, {
  bool isBankResource = false,
  bool mainOnly = false,
  String title = 'انتخاب واحد پولی',
}) {
  return showPoolatoSheet<Map<String, dynamic>>(
    context,
    size: const SheetSize.percent(95),
    title: title,
    builder: (_) => CurrenciesBottomSheet(isBankResource: isBankResource, mainOnly: mainOnly),
  );
}

class CurrenciesBottomSheet extends StatefulWidget {
  const CurrenciesBottomSheet({super.key, this.isBankResource = false, this.mainOnly = false});

  final bool isBankResource;
  final bool mainOnly;

  @override
  State<CurrenciesBottomSheet> createState() => _CurrenciesBottomSheetState();
}

class _CurrenciesBottomSheetState extends State<CurrenciesBottomSheet> {
  String _searchTerm = '';
  Timer? _debounce;

  List<Map<String, dynamic>> get _baseCurrencies => widget.mainOnly
      ? [for (final c in currencies) if (c['name'] == 'تومان' || c['name'] == 'ریال') c]
      : [for (final c in currencies) c];

  late List<Map<String, dynamic>> _searchedCurrencies = _baseCurrencies;

  bool _isCurrencyDisabled(Map<String, dynamic> currency) {
    if (!widget.isBankResource) return false;
    return currency['name'] != 'ریال' && currency['name'] != 'تومان';
  }

  // watched rather than on input, so clearing the field resets the list too
  void _onSearch(String query) {
    setState(() => _searchTerm = query);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _searchedCurrencies = [
          for (final c in _baseCurrencies)
            if ('${c['name']}'.contains(query)) c,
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
    return Padding(
      padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.mainOnly) ...[
            BaseTextInputNew(
              name: 'search',
              placeholder: 'جستجو',
              prependIcon: 'search',
              clearable: true,
              value: _searchTerm,
              onChanged: _onSearch,
            ),
            SizedBox(height: space(2)),
          ],
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.only(bottom: space(8)),
              itemCount: _searchedCurrencies.length,
              itemBuilder: (context, index) {
                final currency = _searchedCurrencies[index];
                final disabled = _isCurrencyDisabled(currency);
                final isLast = index == _searchedCurrencies.length - 1;
                return AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: disabled ? 0.4 : 1,
                  child: GestureDetector(
                    key: ValueKey('currency-${currency['en']}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: disabled ? null : () => Navigator.of(context).pop(currency),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: space(3)),
                      decoration: BoxDecoration(
                        border: isLast ? null : Border(bottom: BorderSide(color: p.border10)),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: BaseIcon('${currency['icon']}', path: '/currencies', size: 36),
                          ),
                          SizedBox(width: space(2)),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${currency['name']}',
                                style: TextStyle(
                                  fontFamily: kFontFamily,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: p.textOnMain10,
                                ),
                              ),
                              Text(
                                '${currency['country']}',
                                style: TextStyle(
                                  fontFamily: kFontFamily,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: p.textOnMain30,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(width: space(2)),
                          Expanded(
                            child: Text(
                              '${currency['symbol']}',
                              textAlign: TextAlign.left,
                              style: PoolatoTypography.caption.copyWith(color: p.textOnMain10),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
