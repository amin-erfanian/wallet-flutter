// What the rates page (currency.vue) and the asset picker
// (asset-selection.vue) draw the same way: the tabs with the search, the
// rates by category, the empty states, adding a custom asset, and a custom
// asset's edit/delete menu.
//
// The categories are lazy slivers: the stock exchanges have hundreds of
// rates, too many to build at once (so a category opens without the web's
// height animation).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/common/base/base_text_input.dart';
import '../../../components/general/action_bottom_sheet.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../assets/custom_asset_value_form.dart';
import 'rate_row.dart';

/// The tabs, the search and which categories are open.
mixin RateLists<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  // the favorites first when there are any
  late String selectorType = ref.read(assetsProvider).favoriteAssetsValue.isNotEmpty ? 'favorite' : 'all';
  String searchTerm = '';
  final Set<String> _expandedCategories = {};

  String get _query => searchTerm.trim().toLowerCase();
  bool get isSearching => _query.isNotEmpty;

  bool _matchesSearch(Rec asset) =>
      !isSearching ||
      '${asset['name'] ?? ''}'.toLowerCase().contains(_query) ||
      '${asset['key'] ?? ''}'.toLowerCase().contains(_query);

  List<Rec> shownFavorites(AssetsState state) => state.favoriteAssets.where(_matchesSearch).toList();

  List<AssetCategory> shownCategories(AssetsState state) => [
        for (final category in state.assetsByCategory)
          if (category.items.where(_matchesSearch).toList() case final items when items.isNotEmpty)
            (key: category.key, labelFa: category.labelFa, items: items),
      ];

  Widget rateControls(PoolatoColors p, AssetsState state) => Column(
        spacing: space(3),
        children: [
          BaseTabSwitcher(
            // like the loans, checks and notes pages' tabs
            backgroundColor: p.onSurfaceVariant.withValues(alpha: 0.12),
            value: selectorType,
            tabs: [
              (
                key: 'favorite',
                label: state.favoriteAssets.isNotEmpty
                    ? 'علاقه‌مندی‌ها (${state.favoriteAssets.length})'
                    : 'علاقه‌مندی‌ها',
              ),
              (key: 'all', label: 'همه'),
            ],
            onChanged: (type) => setState(() => selectorType = type),
          ),
          BaseTextInput(
            key: const ValueKey('rates-search'),
            variant: InputVariant.outlined,
            placeholder: 'جستجو',
            prependIcon: 'search',
            value: searchTerm,
            onChanged: (value) => setState(() => searchTerm = value),
          ),
        ],
      );

  /// All, by category, each folded until opened; a search shows every
  /// matching category open. [onSelect] makes the rows tappable.
  List<Widget> rateCategories(PoolatoColors p, AssetsState state, List<AssetCategory> categories,
      {ValueChanged<Rec>? onSelect}) {
    final line = BorderSide(color: p['surface-outline-variant']);
    final corner = Radius.circular(space(4));
    final slivers = <Widget>[];
    for (final category in categories) {
      final isExpanded = isSearching || _expandedCategories.contains(category.key);
      slivers.add(SliverToBoxAdapter(
        child: Semantics(
          button: true,
          expanded: isExpanded,
          child: GestureDetector(
            key: ValueKey('rates-category-${category.key}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              if (!_expandedCategories.remove(category.key)) _expandedCategories.add(category.key);
            }),
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
              decoration: BoxDecoration(
                color: p.surfaceContainer,
                borderRadius: isExpanded ? BorderRadius.vertical(top: corner) : BorderRadius.all(corner),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      spacing: space(2),
                      children: [
                        Flexible(
                          child:
                              Text(category.labelFa, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                        ),
                        RateCount(category.items.length),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: isExpanded ? 0.25 : -0.25,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.ease,
                    child: BaseIcon('chevron-left', size: 16, color: p.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ));
      if (isExpanded) {
        slivers.add(SliverList.builder(
          itemCount: category.items.length,
          itemBuilder: (context, index) {
            final asset = category.items[index];
            final isLast = index == category.items.length - 1;
            return GestureDetector(
              key: ValueKey('rate-${asset['key']}'),
              behavior: HitTestBehavior.opaque,
              onTap: onSelect == null ? null : () => onSelect(asset),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: p.surfaceContainer,
                  borderRadius: isLast ? BorderRadius.vertical(bottom: corner) : null,
                ),
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
                  decoration: BoxDecoration(border: Border(top: line)),
                  child: RateRow(
                    asset: asset,
                    isFavorite: state.favoriteAssetsValue.contains(asset['key']),
                    onOpenOptions: category.key == 'custom' ? () => openCustomRateOptions(context, ref, asset) : null,
                  ),
                ),
              ),
            );
          },
        ));
      }
      slivers.add(SliverToBoxAdapter(child: SizedBox(height: space(3))));
    }
    return slivers;
  }
}

/// A count in a pill, beside a title.
class RateCount extends StatelessWidget {
  const RateCount(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: p['surface-outline-variant'], borderRadius: BorderRadius.circular(999)),
      child: Text(
        '$count',
        style: TextStyle(
          fontFamily: kFontFamily,
          fontSize: 11,
          height: 16 / 11,
          fontWeight: FontWeight.w500,
          color: p.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A favorite's own card.
class RateCard extends StatelessWidget {
  const RateCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: space(2.5)),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: context.palette.surfaceContainer,
              borderRadius: BorderRadius.circular(space(4)),
            ),
            child: child,
          ),
        ),
      );
}

class RatesEmpty extends StatelessWidget {
  const RatesEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.actionText,
    this.onAction,
  });

  final String icon;
  final String title;
  final String text;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(10), horizontal: space(6)),
      child: Column(
        spacing: space(2),
        children: [
          Container(
            width: 56,
            height: 56,
            margin: EdgeInsets.only(bottom: space(1)),
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainer),
            child: BaseIcon(icon, size: 26, color: p.warning),
          ),
          Text(title,
              textAlign: TextAlign.center, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
          Text(text,
              textAlign: TextAlign.center, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
          if (actionText != null)
            GestureDetector(
              key: const ValueKey('rates-empty-action'),
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Container(
                margin: EdgeInsets.only(top: space(2)),
                padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
                decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(999)),
                child: Text(actionText!,
                    style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurface)),
              ),
            ),
        ],
      ),
    );
  }
}

/// افزودن دارایی دلخواه, under the categories.
class AddCustomRateCard extends StatelessWidget {
  const AddCustomRateCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey('rates-add-custom'),
        behavior: HitTestBehavior.opaque,
        onTap: () => showCreateAssetValue(context),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: Row(
            spacing: space(3),
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(space(2))),
                child: BaseIcon('add', size: 18, color: p.onSurface),
              ),
              Expanded(
                child: Text('افزودن دارایی دلخواه',
                    style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A custom asset's ⋮: edit or delete it.
Future<void> openCustomRateOptions(BuildContext context, WidgetRef ref, Rec customValue) async {
  final action = await showAlterBottomAction(context, title: 'عملیات');
  if (!context.mounted) return;
  if (action == 'edit') {
    await showEditAssetValue(context, customValue);
  } else if (action == 'delete') {
    await confirmDeleteCustomRate(context, ref, customValue);
  }
}

/// Asks, then deletes the custom asset; whether it was deleted.
Future<bool> confirmDeleteCustomRate(BuildContext context, WidgetRef ref, Rec customValue) {
  final store = ref.read(assetsProvider.notifier);
  return showConfirmationModal(
    context,
    variant: ConfirmationVariant.danger,
    title: 'آیا نسبت به حذف دارایی دلخواه اطمینان دارین؟',
    hint: 'در صورتی که دارایی با این عنوان افزوده باشید، آن دارایی نیز حذف خواهد شد.',
    confirmText: 'حذف کن!',
    cancelText: 'نه! بیخیال',
    onConfirm: () => store.deleteCustomAssetValue(customValue),
  );
}
