// Port of views/tools/assets/asset-selection.vue: picks the asset of a new
// buy or sell: the rates page's list, where tapping a rate chooses it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/shared/form_fields.dart' show sheetKeyboardInset;
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../currency/rate_lists.dart';
import '../currency/rate_row.dart';

Future<Rec?> showAssetSelection(BuildContext context) => showPoolatoSheet<Rec>(
      context,
      size: const SheetSize.full(),
      mutedHandle: true,
      backgroundColor: context.palette.surface,
      builder: (_) => const AssetSelection(),
    );

class AssetSelection extends ConsumerStatefulWidget {
  const AssetSelection({super.key});

  @override
  ConsumerState<AssetSelection> createState() => _AssetSelectionState();
}

class _AssetSelectionState extends ConsumerState<AssetSelection> with RateLists<AssetSelection> {
  bool _isUpdatingPrices = false;

  void _select(Rec asset) => Navigator.of(context).pop(asset);

  Future<void> _updatePrices() async {
    if (_isUpdatingPrices) return;
    _isUpdatingPrices = true;
    try {
      await ref.read(assetsProvider.notifier).getLatestAssetsValueFromServer();
    } catch (error) {
      debugPrint('$error');
    } finally {
      _isUpdatingPrices = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(assetsProvider);
    return CustomScrollView(
      key: const ValueKey('asset-selection'),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(space(4), space(3), space(4), space(3)),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: space(3),
              children: [
                Text('انتخاب دارایی', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                rateControls(p, state),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(6) + sheetKeyboardInset(context)),
          sliver: SliverMainAxisGroup(
            slivers: selectorType == 'favorite' ? [_favorites(state)] : _all(p, state),
          ),
        ),
      ],
    );
  }

  // in their order on the rates page
  Widget _favorites(AssetsState state) {
    final favorites = shownFavorites(state);
    if (favorites.isEmpty) {
      return SliverToBoxAdapter(
        child: RatesEmpty(
          icon: 'star-outline',
          title: searchTerm.isNotEmpty ? 'چیزی پیدا نشد' : 'هنوز علاقه‌مندی نداری',
          text: searchTerm.isNotEmpty
              ? 'در علاقه‌مندی‌ها دارایی‌ای با «$searchTerm» نیست.'
              : 'با ستارهٔ کنار هر دارایی در تب «همه»، آن را این‌جا داشته باش.',
        ),
      );
    }
    return SliverList.builder(
      itemCount: favorites.length,
      itemBuilder: (context, index) => RateCard(
        key: ValueKey('favorite-${favorites[index]['key']}'),
        onTap: () => _select(favorites[index]),
        child: RateRow(asset: favorites[index], isFavorite: true),
      ),
    );
  }

  List<Widget> _all(PoolatoColors p, AssetsState state) {
    final categories = shownCategories(state);
    return [
      ...rateCategories(p, state, categories, onSelect: _select),
      if (categories.isEmpty)
        SliverToBoxAdapter(
          child: searchTerm.isNotEmpty
              ? RatesEmpty(
                  icon: 'info-circle.outline',
                  title: 'چیزی پیدا نشد',
                  text: 'دارایی‌ای با «$searchTerm» پیدا نشد.',
                )
              : RatesEmpty(
                  icon: 'info-circle.outline',
                  title: 'نرخی دریافت نشده',
                  text: 'برای دریافت ارزش دارایی‌ها به اینترنت متصل شوید.',
                  actionText: 'دریافت نرخ‌ها',
                  onAction: _updatePrices,
                ),
        ),
      if (searchTerm.isEmpty) const SliverToBoxAdapter(child: AddCustomRateCard()),
    ];
  }
}
