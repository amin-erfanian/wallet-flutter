// Port of components/shared/resource-bottom-sheet.component.vue: pick a
// wallet or (with [types] holding both) a contact, one tab each, searchable.
// Completes with the picked item. Empty, it offers to add one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../stores/resource/resource_notifier.dart';
import '../../theme/palette_tokens.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/bank_logo_utilities.dart';
import '../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../views/add_resource/add_resource_view.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_tab_switcher.dart';
import '../common/base/base_text_input_new.dart';
import '../view_component/tools/credit/credit_provider_logo.dart';
import 'selectable_tile.dart';

/// Filled in by Phase 10 (contacts store). Until then the contact tab isn't
/// offered: there's nothing to pick from or add to.
class ResourceSheetHooks {
  /// contactsStore.sortedContacts
  static ProviderListenable<List<Map<String, dynamic>>>? sortedContacts;

  /// `<AddContact v-model />`
  static Future<void> Function(BuildContext context)? openAddContact;
}

const List<TabItem> _typeTabs = [
  (key: 'wallet', label: 'کیف پول'),
  (key: 'contact', label: 'مخاطب'),
];

bool isContactParty(Object? party) =>
    party is Map && (_truthy(party['phone']) || _truthy(party['sharedTransactionIds']));

bool _truthy(Object? v) => v != null && v != false && v != '' && v != 0;

Future<Map<String, dynamic>?> showResourceBottomSheet(
  BuildContext context, {
  String title = 'از حساب',
  List<String> types = const ['wallet'],
  List<String>? walletCurrencies,
  bool withCredit = false,
  Map<String, dynamic>? selectedResource,
}) {
  return showPoolatoSheet<Map<String, dynamic>>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => ResourceBottomSheet(
      title: title,
      types: types,
      walletCurrencies: walletCurrencies,
      withCredit: withCredit,
      selectedResource: selectedResource,
    ),
  );
}

class ResourceBottomSheet extends ConsumerStatefulWidget {
  const ResourceBottomSheet({
    super.key,
    this.title = 'از حساب',
    this.types = const ['wallet'],
    this.walletCurrencies,
    this.withCredit = false,
    this.selectedResource,
  });

  final String title;

  /// 'wallet' and/or 'contact', one tab each
  final List<String> types;

  /// only wallets in these currencies, e.g. settling a debt in dollars
  final List<String>? walletCurrencies;

  /// credit wallets too, after the others: for a purchase, or a transfer that
  /// pays the service
  final bool withCredit;
  final Map<String, dynamic>? selectedResource;

  @override
  ConsumerState<ResourceBottomSheet> createState() => _ResourceBottomSheetState();
}

class _ResourceBottomSheetState extends ConsumerState<ResourceBottomSheet> {
  final _contentKey = GlobalKey();
  late String _selectedType;
  String _searchTerm = '';
  double? _fullListHeight;

  List<String> get _availableTypes => widget.types
      .where((t) => t == 'wallet' || (t == 'contact' && ResourceSheetHooks.sortedContacts != null))
      .toList();

  @override
  void initState() {
    super.initState();
    // opens on the tab of the current pick, else the first one
    final picked = widget.selectedResource == null
        ? null
        : (isContactParty(widget.selectedResource) ? 'contact' : 'wallet');
    final available = _availableTypes;
    _selectedType = available.contains(picked) ? picked! : (available.isNotEmpty ? available.first : 'wallet');
  }

  String get _query => _searchTerm.trim();

  void _setSearch(String value) {
    // the sheet is sized by the tab's full list; while searching it holds
    // that height instead of shrinking with the filtered list
    if (value.trim().isNotEmpty && _query.isEmpty) {
      _fullListHeight = _contentKey.currentContext?.size?.height;
    }
    setState(() => _searchTerm = value);
  }

  void _setType(String type) => setState(() {
        // a fresh search each time the tab changes
        _selectedType = type;
        _searchTerm = '';
      });

  bool _isSelected(Map<String, dynamic> item) =>
      widget.selectedResource != null && widget.selectedResource!['id'] == item['id'];

  Future<void> _addItem() async {
    if (_selectedType == 'wallet') {
      await showAddResourceFlow(context, ref);
    } else {
      await ResourceSheetHooks.openAddContact?.call(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isWallet = _selectedType == 'wallet';
    final wallets = [
      ...ref.watch(sortedResourcesProvider),
      if (widget.withCredit) ...ref.watch(creditWalletsProvider),
    ];
    final contactsListenable = ResourceSheetHooks.sortedContacts;
    final List<Map<String, dynamic>> items;
    if (isWallet) {
      final currencies = widget.walletCurrencies;
      items = currencies == null
          ? wallets
          : wallets.where((r) => currencies.contains(r['currency'])).toList();
    } else {
      items = contactsListenable == null ? const [] : ref.watch(contactsListenable);
    }
    final searched = items.where((i) => '${i['name'] ?? ''}'.contains(_query)).toList();
    final tabs = _typeTabs.where((t) => _availableTypes.contains(t.key)).toList();
    final emptyStyle = PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant);

    final children = <Widget>[
      SheetTitle(widget.title),
      if (tabs.length > 1)
        SizedBox(
          height: 40,
          child: BaseTabSwitcher(tabs: tabs, value: _selectedType, onChanged: _setType, tabHeight: 32),
        ),
      if (items.isNotEmpty) ...[
        BaseTextInputNew(
          key: ValueKey('resource-search-$_selectedType'),
          name: 'resource-search',
          placeholder: isWallet ? 'جستجو در کیف پول‌ها' : 'جستجو در مخاطبین',
          prependIcon: 'search.outline',
          clearable: true,
          value: _searchTerm,
          onChanged: _setSearch,
        ),
        if (searched.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final item in searched) ...[
                if (item != searched.first) SizedBox(height: space(3)),
                _itemTile(p, item),
              ],
            ],
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(6)),
            child: Text(isWallet ? 'کیف پولی پیدا نشد' : 'مخاطبی پیدا نشد',
                textAlign: TextAlign.center, style: emptyStyle),
          ),
      ] else ...[
        Padding(
          padding: EdgeInsets.symmetric(vertical: space(6)),
          child: Column(
            children: [
              Text(isWallet ? 'هیچ کیف پولی ندارید!' : 'هیچ مخاطبی ندارید!',
                  textAlign: TextAlign.center, style: emptyStyle),
              Text('لطفا برای ادامه حداقل یک ${isWallet ? 'کیف پول' : 'مخاطب'} ایجاد کنید',
                  textAlign: TextAlign.center, style: emptyStyle),
            ],
          ),
        ),
        BaseButton(
          isBlock: true,
          onPressed: _addItem,
          child: Text(isWallet ? 'افزودن کیف پول' : 'افزودن مخاطب'),
        ),
      ],
    ];

    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: _query.isNotEmpty ? (_fullListHeight ?? 0) : 0),
        child: Padding(
          key: _contentKey,
          padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(8)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: space(6)),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _itemTile(PoolatoColors p, Map<String, dynamic> item) {
    final selected = _isSelected(item);
    // a bank logo keeps its own colors, other icons take theirs
    final isBankLogo = item['color'] == bankLogoColor;
    return SelectableTile(
      key: ValueKey('resource-item-${item['id']}'),
      selected: selected,
      onTap: () => Navigator.of(context).pop(item),
      child: Row(
        children: [
          if (isCreditWallet(item))
            CreditProviderLogo.of(item, size: 24)
          else
            BaseIcon('${item['icon']}', size: 24, color: isBankLogo ? null : iconColors['${item['color']}']),
          SizedBox(width: space(2)),
          Expanded(
            child: Text(
              '${item['name']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface),
            ),
          ),
          if (selected) ...[SizedBox(width: space(2)), const SelectedCheck()],
        ],
      ),
    );
  }
}
