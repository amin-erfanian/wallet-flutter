// Port of views/tools/currency/currency.vue: the rates page. The favorites in
// their own order (dragged by the handle) or the chosen sort, and every rate
// by category; searching, refreshing the prices, and the user's own assets.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/scroll_fade.dart';
import '../../../components/general/flip_reorder.dart';
import '../../../components/general/options.dart';
import '../../../constants/asset_sort.dart';
import '../../../layout/page_layout.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'rate_lists.dart';
import 'rate_row.dart';

class CurrencyView extends ConsumerStatefulWidget {
  const CurrencyView({super.key});

  @override
  ConsumerState<CurrencyView> createState() => _CurrencyViewState();
}

class _CurrencyViewState extends ConsumerState<CurrencyView>
    with SingleTickerProviderStateMixin, RateLists<CurrencyView> {
  // 'success' or 'error', shown next to the button for a moment
  String? _refreshResult;
  Timer? _resultTimer;

  bool _isUpdatingPrices = false;

  // The icon spins while updating and stops only at the end of a full turn,
  // back where it started, instead of jumping there mid-turn
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && _isUpdatingPrices) _spin.forward(from: 0);
      });
    final store = ref.read(assetsProvider.notifier);
    ref.listenManual(assetsProvider.select((s) => s.assetsValue), (_, _) => store.getAssets());
    store.getAssets();
  }

  @override
  void dispose() {
    _resultTimer?.cancel();
    _spin.dispose();
    super.dispose();
  }

  void _showRefreshResult(String result) {
    if (!mounted) return;
    _resultTimer?.cancel();
    setState(() => _refreshResult = result);
    _resultTimer = Timer(const Duration(milliseconds: 2000), () => setState(() => _refreshResult = null));
  }

  Future<void> _updatePrices() async {
    if (_isUpdatingPrices) return;
    _isUpdatingPrices = true;
    _resultTimer?.cancel();
    setState(() => _refreshResult = null);
    if (!_spin.isAnimating) unawaited(_spin.forward(from: 0));
    try {
      await ref.read(assetsProvider.notifier).getLatestAssetsValueFromServer();
      _showRefreshResult('success');
    } catch (error) {
      debugPrint('$error');
      _showRefreshResult('error');
    } finally {
      _isUpdatingPrices = false;
    }
  }

  // the favorites without a rate yet keep their places, after the rest
  void _saveFavoriteOrder(List<Rec> favorites, int oldIndex, int newIndex) {
    final keys = [for (final asset in favorites) '${asset['key']}'];
    keys.insert(newIndex, keys.removeAt(oldIndex));
    final shown = keys.toSet();
    ref.read(assetsProvider.notifier).reorderFavorites([
      ...keys,
      for (final key in ref.read(assetsProvider).favoriteAssetsValue)
        if (!shown.contains(key)) key,
    ]);
  }

  void _handleMenuAction(String key) {
    if (!FAVORITE_SORT_MODES.values.contains(key)) return;
    ref.read(assetsProvider.notifier).setFavoriteSortMode(key);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(assetsProvider);
    return PageLayout(
      // header and tabs stay put; only the list scrolls
      header: ScrollFade(
        color: p.surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BaseReturnHeader(title: 'نرخ ارز', returnPath: '/tools', isSticky: false, appendCorner: _corner(p, state)),
            Padding(
              padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(3)),
              child: Column(
                spacing: space(3),
                children: [
                  rateControls(p, state),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: space(1)),
                    child: Row(
                      spacing: space(1.5),
                      children: [
                        BaseIcon('clock.outline', size: 14, color: p.onSurfaceVariant),
                        Expanded(
                          child: Text(
                            'آخرین بروزرسانی قیمت‌ها: ${state.lastCurrencySyncPhrase}',
                            style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      builder: (context, insets) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(6)) + insets,
            sliver: SliverMainAxisGroup(
              slivers: selectorType == 'favorite' ? [_favorites(state)] : _all(p, state),
            ),
          ),
        ],
      ),
    );
  }

  Widget _corner(PoolatoColors p, AssetsState state) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // the refresh's result, slid out of the button for a moment; it
          // takes no room, so the title and the buttons don't move
          SizedBox(
            width: 0,
            height: 40,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  // the button is on the left: the pill sits just right of it
                  left: space(1.5),
                  top: 5,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    reverseDuration: const Duration(milliseconds: 300),
                    switchInCurve: const Cubic(0.2, 0.9, 0.3, 1.2),
                    switchOutCurve: Curves.easeOut,
                    // out of the refresh button and back into it
                    transitionBuilder: (child, animation) => AnimatedBuilder(
                      animation: animation,
                      child: child,
                      builder: (context, child) => Opacity(
                        opacity: animation.value.clamp(0, 1),
                        child: Transform.translate(
                          offset: Offset(-28 * (1 - animation.value), 0),
                          child: Transform.scale(scale: 0.6 + 0.4 * animation.value, child: child),
                        ),
                      ),
                    ),
                    child: _refreshResult == null ? const SizedBox.shrink() : _resultPill(p, _refreshResult!),
                  ),
                ),
              ],
            ),
          ),
          BaseHeaderButton(
            key: const ValueKey('rates-refresh'),
            icon: 'refresh',
            label: 'بروزرسانی قیمت‌ها',
            iconTurns: _spin,
            onPressed: _updatePrices,
          ),
          // sorting is for the favorites; the rest go by category
          if (selectorType == 'favorite' && state.favoriteAssets.length > 1) ...[
            SizedBox(width: space(3)),
            Options(
              options: [
                OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
                  for (final mode in FAVORITE_SORT_MODES.values)
                    OptionItem(
                      key: mode,
                      text: FAVORITE_SORT_MODE_MAPPER[mode]!,
                      icon: state.favoriteSortMode == mode ? 'tick' : null,
                    ),
                ]),
              ],
              onOptionClick: _handleMenuAction,
            ),
          ],
        ],
      );

  Widget _resultPill(PoolatoColors p, String result) {
    final isSuccess = result == 'success';
    final color = isSuccess ? p['on-success-container'] : p.error;
    return Container(
      key: ValueKey('rates-result-$result'),
      height: 30,
      padding: EdgeInsets.symmetric(horizontal: space(3)),
      decoration: BoxDecoration(
        color: p[isSuccess ? 'success-container' : 'error-container'],
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: space(1),
        children: [
          BaseIcon(isSuccess ? 'tick' : 'close', size: 14, color: color),
          Text(isSuccess ? 'بروز شد' : 'بروزرسانی نشد',
              softWrap: false,
              style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: color)),
        ],
      ),
    );
  }

  // a card each, in their own order or the chosen sort
  Widget _favorites(AssetsState state) {
    final favorites = shownFavorites(state);
    if (favorites.isEmpty) {
      return SliverToBoxAdapter(
        child: searchTerm.isNotEmpty
            ? RatesEmpty(
                icon: 'star-outline',
                title: 'چیزی پیدا نشد',
                text: 'در علاقه‌مندی‌ها ارزی با «$searchTerm» نیست.',
              )
            : RatesEmpty(
                icon: 'star-outline',
                title: 'هنوز علاقه‌مندی نداری',
                text: 'با ستارهٔ کنار هر ارز در تب «همه»، آن را این‌جا داشته باش.',
                actionText: 'رفتن به همه',
                onAction: () => setState(() => selectorType = 'all'),
              ),
      );
    }

    Widget card(Rec asset, [Widget Function(Widget)? dragHandle]) => RateCard(
          key: ValueKey('favorite-${asset['key']}'),
          child: RateRow(asset: asset, isFavorite: true, dragHandle: dragHandle),
        );
    // by hand only in their own order, and with all of them shown
    if (state.favoriteSortMode != FAVORITE_SORT_MODES['CUSTOM'] || isSearching) {
      return SliverList.list(children: [for (final asset in favorites) card(asset)]);
    }
    return SliverToBoxAdapter(
      child: ReorderableCards(
        itemCount: favorites.length,
        keyOf: (index) => ValueKey(favorites[index]['key']),
        onReorder: (oldIndex, newIndex) => _saveFavoriteOrder(favorites, oldIndex, newIndex),
        itemBuilder: (index, dragHandle) => card(favorites[index], dragHandle),
      ),
    );
  }

  List<Widget> _all(PoolatoColors p, AssetsState state) {
    final categories = shownCategories(state);
    return [
      ...rateCategories(p, state, categories),
      if (categories.isEmpty)
        SliverToBoxAdapter(
          child: searchTerm.isNotEmpty
              ? RatesEmpty(
                  icon: 'info-circle.outline',
                  title: 'چیزی پیدا نشد',
                  text: 'ارزی با «$searchTerm» پیدا نشد.',
                )
              : RatesEmpty(
                  icon: 'info-circle.outline',
                  title: 'نرخی دریافت نشده',
                  text: 'برای دریافت نرخ‌ها به اینترنت متصل شوید.',
                  actionText: 'دریافت نرخ‌ها',
                  onAction: _updatePrices,
                ),
        ),
      if (searchTerm.isEmpty) const SliverToBoxAdapter(child: AddCustomRateCard()),
    ];
  }
}
