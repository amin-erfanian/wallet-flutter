// Port of components/shared/currencies-bottom-sheet.component.vue (2.0).
// A 95% sheet with a title, a search field (300ms debounce: name, country or
// English name) and the currencies as outlined rows. Only the main one of
// toman and rial is listed; its row has a "واحد اصلی" badge that opens a
// second sheet to change the main currency (saved like settings does), and
// the list follows it. [mainOnly] (settings, intro) shows MainCurrencyChoice
// instead, in a content-sized sheet. [isBankResource] greys out (and
// ignores) everything but toman and rial.
// Picking one closes the sheet with it (every Vue parent closed it on
// `select:currency`).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../composables/use_main_currency.dart';
import '../../constants/currencies.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input_new.dart';
import 'main_currency_choice.dart';

const _rialToman = ['تومان', 'ریال'];

/// Opens the sheet; completes with the picked currency, or null.
Future<Map<String, dynamic>?> showCurrenciesBottomSheet(
  BuildContext context, {
  bool isBankResource = false,
  bool mainOnly = false,
  String title = 'انتخاب واحد پولی',
}) {
  return showPoolatoSheet<Map<String, dynamic>>(
    context,
    size: mainOnly ? const SheetSize.content() : const SheetSize.percent(95),
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => CurrenciesBottomSheet(isBankResource: isBankResource, mainOnly: mainOnly, title: title),
  );
}

class CurrenciesBottomSheet extends ConsumerStatefulWidget {
  const CurrenciesBottomSheet({
    super.key,
    this.isBankResource = false,
    this.mainOnly = false,
    this.title = 'انتخاب واحد پولی',
  });

  final bool isBankResource;

  /// choosing the main currency itself: toman or rial
  final bool mainOnly;
  final String title;

  @override
  ConsumerState<CurrenciesBottomSheet> createState() => _CurrenciesBottomSheetState();
}

class _CurrenciesBottomSheetState extends ConsumerState<CurrenciesBottomSheet> {
  String _searchTerm = '';
  Timer? _debounce;
  String? _listedFor;
  List<Map<String, dynamic>> _searchedCurrencies = const [];

  String get _mainCurrencyName {
    final name = ref.watch(mainCurrencyProvider).mainCurrency?['name'];
    return name is String && name.isNotEmpty ? name : 'تومان';
  }

  // Choosing the main currency offers both toman and rial. Anywhere else
  // only the main one of the two is offered, with the other currencies
  List<Map<String, dynamic>> _baseCurrencies(String mainName) => widget.mainOnly
      ? [for (final c in currencies) if (_rialToman.contains(c['name'])) c]
      : [for (final c in currencies) if (!_rialToman.contains(c['name']) || c['name'] == mainName) c];

  // a bank wallet is in toman or rial
  bool _isCurrencyDisabled(Map<String, dynamic> currency) =>
      widget.isBankResource && !_rialToman.contains(currency['name']);

  // the main currency's row, outside choosing the main currency itself
  bool _isMainUnit(Map<String, dynamic> currency, String mainName) =>
      !widget.mainOnly && currency['name'] == mainName;

  // watched rather than on input, so clearing the field resets the list too
  void _onSearch(String query) {
    setState(() => _searchTerm = query);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final term = query.trim().toLowerCase();
      setState(() {
        _searchedCurrencies = [
          for (final c in _baseCurrencies(_listedFor ?? 'تومان'))
            if ('${c['name']}'.contains(term) ||
                '${c['country'] ?? ''}'.contains(term) ||
                '${c['en'] ?? ''}'.toLowerCase().contains(term))
              c,
        ];
      });
    });
  }

  // saves it as the main currency, as settings does; the list is rebuilt
  // with it (the base currencies follow the main currency)
  Future<void> _openUnitSheet() async {
    final p = context.palette;
    await showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) => _SheetBody(
        title: 'واحد پولی اصلی',
        child: MainCurrencyChoice(
          current: _mainCurrencyNameRead(),
          onSubmit: (currency) {
            ref.read(userProvider.notifier).setCurrency(currency);
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  String _mainCurrencyNameRead() {
    final name = ref.read(mainCurrencyProvider).mainCurrency?['name'];
    return name is String && name.isNotEmpty ? name : 'تومان';
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mainName = _mainCurrencyName;
    // the main currency may change (from the badge), and the list with it
    if (_listedFor != mainName) {
      _listedFor = mainName;
      _searchTerm = '';
      _debounce?.cancel();
      _searchedCurrencies = _baseCurrencies(mainName);
    }

    if (widget.mainOnly) {
      return _SheetBody(
        title: widget.title,
        child: MainCurrencyChoice(
          current: mainName,
          onSubmit: (currency) => Navigator.of(context).pop(currency),
        ),
      );
    }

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
                Text(widget.title, style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                SizedBox(height: space(4)),
                BaseTextInputNew(
                  key: ValueKey('currency-search-$mainName'),
                  name: 'search',
                  placeholder: 'جستجو در واحدهای پولی',
                  prependIcon: 'search.outline',
                  clearable: true,
                  value: _searchTerm,
                  onChanged: _onSearch,
                ),
                SizedBox(height: space(4)),
              ],
            ),
          ),
          Expanded(
            child: _searchedCurrencies.isEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: space(6)),
                    child: Text(
                      'واحد پولی‌ای پیدا نشد',
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(space(5), 0, space(5), space(8)),
                    itemCount: _searchedCurrencies.length,
                    separatorBuilder: (_, _) => SizedBox(height: space(2)),
                    itemBuilder: (context, index) => _row(p, _searchedCurrencies[index], mainName),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _badge(PoolatoColors p, {required Widget child}) => Container(
        constraints: const BoxConstraints(minWidth: 32),
        padding: EdgeInsets.symmetric(vertical: 4, horizontal: space(2)),
        decoration: BoxDecoration(
          color: p['surface-container-high'],
          borderRadius: BorderRadius.circular(4),
        ),
        child: DefaultTextStyle.merge(
          textAlign: TextAlign.center,
          style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
          child: child,
        ),
      );

  Widget _row(PoolatoColors p, Map<String, dynamic> currency, String mainName) {
    final disabled = _isCurrencyDisabled(currency);
    final isMainUnit = _isMainUnit(currency, mainName);
    final symbol = '${currency['symbol'] ?? ''}';
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: disabled ? 0.4 : 1,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: EdgeInsetsDirectional.only(start: space(2)),
        decoration: BoxDecoration(
          border: Border.all(color: p['surface-outline-variant']),
          borderRadius: BorderRadius.circular(Radii.r3x),
        ),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                key: ValueKey('currency-${currency['en']}'),
                behavior: HitTestBehavior.opaque,
                onTap: disabled ? null : () => Navigator.of(context).pop(currency),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: BaseIcon('${currency['icon']}', path: '/currencies', size: 32),
                      ),
                      SizedBox(width: space(3)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${currency['name']}',
                                style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface)),
                            Text('${currency['country']}',
                                style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      if (!isMainUnit && symbol.isNotEmpty) ...[
                        SizedBox(width: space(3)),
                        _badge(p, child: Text(symbol)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            // one badge: the main unit, which it changes; never picks the
            // row's currency
            if (isMainUnit)
              Padding(
                padding: EdgeInsetsDirectional.only(start: space(1), end: space(3.5)),
                child: Semantics(
                  button: true,
                  label: 'واحد اصلی، تغییر بین تومان و ریال',
                  child: GestureDetector(
                    key: const ValueKey('currency-main-unit'),
                    onTap: _openUnitSheet,
                    child: _badge(
                      p,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('واحد اصلی'),
                          SizedBox(width: space(1)),
                          BaseIcon('edit', size: 14, color: p.onSurface),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The sheet's padded body with its title (`.currencies` + `__title`).
class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(4)),
          child,
        ],
      ),
    );
  }
}
