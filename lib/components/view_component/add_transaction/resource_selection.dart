// Port of components/view-component/add-transaction/resource-selection.component.vue:
// a page listing the wallets (and, with [types] holding both, the contacts
// behind a two-way switch). Used by settings (default wallet), transfer,
// edit-transfer and the debt forms.
// Vue quirks kept: the search box was removed from the template, so there's
// no search; the empty state's + adds a contact, even for wallets.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../router/config/route_names.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_icon.dart';
import '../../shared/resource_bottom_sheet_component.dart' show ResourceSheetHooks;
import 'selection_header.dart';

/// Opens the page in a 95% sheet (settings); completes with the pick.
/// "مدیریت کیف پول‌ها" closes it and opens the wallets page.
Future<Map<String, dynamic>?> showResourceSelection(
  BuildContext context, {
  bool hasBack = false,
  List<String> types = const ['wallet'],
  List<String>? walletCurrencies,
}) async {
  final router = GoRouter.maybeOf(context);
  var manage = false;
  final picked = await showPoolatoSheet<Map<String, dynamic>>(
    context,
    size: const SheetSize.percent(95),
    builder: (sheetContext) => ResourceSelection(
      hasBack: hasBack,
      types: types,
      walletCurrencies: walletCurrencies,
      onBack: () => Navigator.of(sheetContext).pop(),
      onSelect: (item) => Navigator.of(sheetContext).pop(item),
      onManage: () {
        manage = true;
        Navigator.of(sheetContext).pop();
      },
    ),
  );
  if (manage) router?.pushNamed(RouteNames.resources);
  return picked;
}

class ResourceSelection extends ConsumerStatefulWidget {
  const ResourceSelection({
    super.key,
    this.hasBack = true,
    this.types = const ['wallet'],
    this.walletCurrencies,
    required this.onBack,
    required this.onSelect,
    required this.onManage,
  });

  final bool hasBack;
  final List<String> types;

  /// only wallets in these currencies, e.g. settling a debt in dollars
  final List<String>? walletCurrencies;

  /// `change:page 'main'`
  final VoidCallback onBack;

  /// `select:resource` (the page is left first)
  final ValueChanged<Map<String, dynamic>> onSelect;

  /// "مدیریت کیف پول‌ها": `modal:close` + the wallets page
  final VoidCallback onManage;

  @override
  ConsumerState<ResourceSelection> createState() => _ResourceSelectionState();
}

class _ResourceSelectionState extends ConsumerState<ResourceSelection> {
  late String _selectedType = _availableTypes.isNotEmpty ? _availableTypes.first : 'wallet';

  List<String> get _availableTypes => widget.types.where((t) => t == 'wallet' || t == 'contact').toList();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final available = _availableTypes;
    if (available.isNotEmpty && !available.contains(_selectedType)) _selectedType = available.first;

    final sorted = ref.watch(sortedResourcesProvider);
    final currencies = widget.walletCurrencies;
    final resources = currencies == null ? sorted : sorted.where((r) => currencies.contains(r['currency'])).toList();
    final contactsListenable = ResourceSheetHooks.sortedContacts;
    final contacts = contactsListenable == null ? const <Map<String, dynamic>>[] : ref.watch(contactsListenable);
    final hasSelectableItems =
        (available.contains('wallet') && resources.isNotEmpty) || (available.contains('contact') && contacts.isNotEmpty);

    Widget row(Map<String, dynamic> item) => Padding(
          padding: EdgeInsets.only(bottom: space(2)),
          child: SelectionRow(
            key: ValueKey('selection-item-${item['id']}'),
            icon: '${item['icon']}',
            colorName: item['color'],
            name: '${item['name']}',
            onTap: () => widget.onSelect(item),
            trailing: const BaseIcon('arrow-left', size: 20, color: Color(0xFF999999)),
          ),
        );

    Widget empty(String first, String second) {
      final style = TextStyle(color: p.textOnMain20, fontFamily: kFontFamily);
      return Padding(
        padding: EdgeInsets.symmetric(vertical: space(8)),
        child: Column(
          children: [Text(first, style: style), Text(second, style: style)],
        ),
      );
    }

    final List<Widget> content;
    if (!hasSelectableItems) {
      content = [
        empty('هیچ کیف پولی ندارید!', 'لطفا برای ادامه حداقل یک کیف پول ایجاد کنید'),
        const Spacer(),
        _AddButton(onTap: () => ResourceSheetHooks.openAddContact?.call(context)),
      ];
    } else {
      content = [
        if (available.length > 1) _TypeSwitch(value: _selectedType, onChanged: (t) => setState(() => _selectedType = t)),
        if (_selectedType == 'wallet')
          Expanded(child: ListView(children: [for (final r in resources) row(r)]))
        else ...[
          if (contacts.isNotEmpty)
            Expanded(child: ListView(children: [for (final c in contacts) row(c)]))
          else ...[
            empty('هیچ مخاطبی ندارید!', 'لطفا برای ادامه حداقل یک مخاطب ایجاد کنید'),
            const Spacer(),
          ],
          _AddButton(onTap: () => ResourceSheetHooks.openAddContact?.call(context)),
        ],
      ];
    }

    return ColoredBox(
      color: p.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionHeader(
            manageLabel: 'مدیریت کیف پول‌ها',
            onManage: widget.onManage,
            onBack: widget.onBack,
            hasBack: widget.hasBack,
          ),
          ...content,
        ],
      ),
    );
  }
}

/// The two-way wallet / contact switch: a white slider under the active one.
class _TypeSwitch extends StatelessWidget {
  const _TypeSwitch({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(String key, String label) => GestureDetector(
          key: ValueKey('selection-type-$key'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(key),
          child: SizedBox(
            width: 100,
            height: 20,
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 300),
                style: PoolatoTypography.bodySmall.copyWith(
                  color: value == key ? const Color(0xFF333333) : Colors.white,
                ),
                child: Text(label),
              ),
            ),
          ),
        );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(4)),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: const Color(0x35333333),
            borderRadius: BorderRadius.circular(Radii.r1x),
          ),
          child: Stack(
            children: [
              AnimatedPositionedDirectional(
                duration: const Duration(milliseconds: 300),
                curve: const Cubic(0.25, 0.1, 0.25, 1.0),
                // right: 1px / 104px of the padded box
                start: value == 'wallet' ? 0 : 102,
                top: 0,
                bottom: 0,
                width: 99,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xEEFFFFFF),
                    borderRadius: BorderRadius.circular(Radii.r1x),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [option('wallet', 'کیف پول'), option('contact', 'مخاطب')],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round + at the bottom end.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: GestureDetector(
          key: const ValueKey('selection-add'),
          onTap: onTap,
          child: Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: context.palette.primary),
            child: const BaseIcon('add', size: 22, color: Color(0xFFFAFAFA)),
          ),
        ),
      ),
    );
  }
}
