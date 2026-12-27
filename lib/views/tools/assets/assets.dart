// Port of views/tools/assets/assets.vue: the assets page. What they're worth
// in total, when the prices were updated, and the assets by value or by hand
// (dragged by the handle). Changing the order slides the cards to their new
// places (FLIP).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/change_badge.dart';
import '../../../components/general/flip_reorder.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../components/general/options.dart';
import '../../../components/general/price_refresh.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/asset_sort.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/is_premium_user_utilities.dart';
import '../../../utilities/js_values.dart';
import 'asset_transaction_form.dart';
import 'select_active_asset.dart';

class AssetsView extends ConsumerStatefulWidget {
  const AssetsView({super.key});

  @override
  ConsumerState<AssetsView> createState() => _AssetsViewState();
}

class _AssetsViewState extends ConsumerState<AssetsView>
    with TickerProviderStateMixin, FlipReorder, PriceRefresh<AssetsView> {
  final bool _isPremium = isPremiumUserSync();

  // the dragged order, shown until the store has the new indexes
  List<Rec>? _dragged;

  @override
  void initState() {
    super.initState();
    showDragHandle = ref.read(assetsProvider).sortMode == ASSET_SORT_MODES['CUSTOM'];
    final store = ref.read(assetsProvider.notifier);
    ref.listenManual(assetsProvider.select((s) => s.assetsValue), (_, _) => store.getAssets());
    unawaited(store.getAssets().then((_) => _askActiveAssets()));
  }

  void _askActiveAssets() {
    if (!mounted || _isPremium || ref.read(assetsProvider).sortedAssets.length <= 2) return;
    if (ref.read(userProvider).data['hasCompletedAssetSelection'] == true) return;
    showSelectActiveAsset(context);
  }

  void _addTransaction() => showAddAssetTransaction(context, title: 'افزودن دارایی جدید');

  void _handleMenuAction(String key) {
    if (!ASSET_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(assetsProvider).sortMode) return;
    animateReorder(() => ref.read(assetsProvider.notifier).setSortMode(key));
    showDragHandleLater(key == ASSET_SORT_MODES['CUSTOM'], kReorderAnimationMs);
  }

  // Saves the dragged order as the assets' indexes (synced to the server)
  Future<void> _updateOrder(List<Rec> shown, int oldIndex, int newIndex) async {
    final reordered = [...shown];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    setState(() => _dragged = reordered);
    try {
      await ref.read(assetsProvider.notifier).reorderAssets(reordered);
    } catch (error) {
      debugPrint('$error');
    }
    if (mounted) setState(() => _dragged = null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(assetsProvider);
    final assets = _isPremium ? state.sortedAssets : activeAssetsFirst(state.sortedAssets);
    final shown = _dragged ?? assets;

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'دارایی‌های من',
            returnPath: '/tools',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: space(3),
              children: [
                BaseHeaderButton(
                  key: const ValueKey('assets-header-add'),
                  icon: 'add',
                  label: 'افزودن دارایی',
                  onPressed: _addTransaction,
                ),
                Options(
                  size: 40,
                  iconSize: 20,
                  triggerColor: p.surfaceContainer,
                  iconColor: p.onSurface,
                  options: [
                    OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
                      for (final (mode, text) in [
                        (ASSET_SORT_MODES['VALUE']!, 'بر اساس ارزش'),
                        (ASSET_SORT_MODES['CUSTOM']!, 'دستی'),
                      ])
                        OptionItem(key: mode, text: text, icon: state.sortMode == mode ? 'tick' : null),
                    ]),
                  ],
                  onOptionClick: _handleMenuAction,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(6)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _summary(p, state),
                  SizedBox(height: space(4)),
                  if (state.sortMode == ASSET_SORT_MODES['CUSTOM'])
                    reorderableCards(
                      itemCount: shown.length,
                      keyOf: (index) => ValueKey(shown[index]['id']),
                      onReorder: (oldIndex, newIndex) => _updateOrder(shown, oldIndex, newIndex),
                      itemBuilder: (index, dragHandle) => _slot(p, state, shown[index], dragHandle),
                    )
                  else
                    for (final asset in assets) _slot(p, state, asset),
                  _addCard(p),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(PoolatoColors p, AssetsState state) {
    final main = ref.watch(mainCurrencyProvider);
    final small = PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant);
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(3),
        children: [
          Row(
            spacing: space(2),
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: space(1),
                  children: [
                    Text('ارزش کل دارایی‌ها', style: small),
                    Row(
                      spacing: space(1),
                      children: [
                        Flexible(
                          child: Text(
                            formatWholeAmount(main.convertToMainCurrency(state.totalAssetsValue, 'تومان')),
                            key: const ValueKey('assets-total'),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
                          ),
                        ),
                        Text('${main.mainCurrency?['name'] ?? ''}', softWrap: false, style: small),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p['info-container']),
                child: BaseIcon('assets', size: 24, color: p['on-info-container']),
              ),
            ],
          ),
          Container(height: 1, color: p['surface-outline-variant']),
          Row(
            spacing: space(1),
            children: [
              BaseIcon('info', size: 16, color: p.warning),
              Expanded(
                child: Text(
                  'آخرین بروز رسانی قیمت‌ها: ${state.lastCurrencySyncPhrase}',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20),
                ),
              ),
              GestureDetector(
                key: const ValueKey('assets-refresh'),
                behavior: HitTestBehavior.opaque,
                onTap: updatePrices,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.ease,
                  height: 26,
                  padding: EdgeInsets.fromLTRB(space(1), 0, space(1.5), 0),
                  decoration: BoxDecoration(
                    color: priceRefreshColor(p),
                    borderRadius: BorderRadius.circular(space(2)),
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: isUpdatingPrices
                        ? Padding(
                            padding: EdgeInsets.only(left: space(1)),
                            child: LoadingCircleTick(size: 20, isLoadingComplete: isPriceUpdateComplete),
                          )
                        : const BaseIcon('refresh', size: 24, color: Color(0xFFFAFAFA)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // every card carries the space(3) gap under it
  Widget _slot(PoolatoColors p, AssetsState state, Rec asset, [Widget Function(Widget)? dragHandle]) => Padding(
        key: ValueKey('asset-slot-${asset['id']}'),
        padding: EdgeInsets.only(bottom: space(3)),
        child: flipCard(asset['id'], _card(p, state, asset, dragHandle)),
      );

  Widget _arrow(PoolatoColors p, String icon) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.background, borderRadius: BorderRadius.circular(space(2))),
        child: BaseIcon(icon, size: 20, color: p.textOnMain10),
      );

  Widget _card(PoolatoColors p, AssetsState state, Rec asset, Widget Function(Widget)? dragHandle) {
    final main = ref.watch(mainCurrencyProvider);
    final isInactive = !_isPremium && state.sortedAssets.length > 2 && !jsTruthy(asset['isActive']);
    final count = assetNumber(asset['count']);
    final price = assetNumber(asset['priceInIRT']);
    final name = PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10);
    return Opacity(
      opacity: isInactive ? 0.6 : 1,
      child: Container(
        constraints: const BoxConstraints(minHeight: 80),
        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(2)),
          border: Border.all(width: 2, color: isInactive ? p.border10 : Colors.transparent),
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              CardDragHandle(shown: showDragHandle, wrap: dragHandle, gap: 4),
              Expanded(
                child: GestureDetector(
                  key: ValueKey('asset-${asset['key']}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context
                      .pushNamed(RouteNames.assetDetail, pathParameters: {'key': '${asset['key']}'}),
                  child: Row(
                    spacing: space(2),
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: space(1),
                          children: [
                            if (jsTruthy(asset['name']))
                              Row(
                                spacing: space(2),
                                children: [
                                  Flexible(
                                    child: Text.rich(
                                      TextSpan(children: [
                                        if (count != 0)
                                          TextSpan(
                                            text: '${formatAssetSize(count)} '
                                                '${jsTruthy(asset['unit']) ? asset['unit'] : 'واحد'} ',
                                            style: TextStyle(color: p.textOnMain20),
                                          ),
                                        TextSpan(text: '${asset['name']}'),
                                      ]),
                                      style: name,
                                    ),
                                  ),
                                  ChangeBadge(changeValue: asset['change24h']),
                                ],
                              )
                            else
                              Text.rich(
                                TextSpan(children: [
                                  TextSpan(text: '${asset['key']}'),
                                  TextSpan(
                                    text: ' (از پولاتو حذف شده) ',
                                    style: PoolatoTypography.bodySmall.copyWith(color: p.error),
                                  ),
                                ]),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: name,
                              ),
                            Text(
                              price != 0
                                  ? '${formatWholeAmount(main.convertToMainCurrency(price, 'تومان') * count)} '
                                      '${main.mainCurrency?['name'] ?? ''}'
                                  : 'قیمت واحد دریافت نشده',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain30),
                            ),
                          ],
                        ),
                      ),
                      _arrow(p, 'arrow-left'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addCard(PoolatoColors p) => GestureDetector(
        key: const ValueKey('assets-add-card'),
        behavior: HitTestBehavior.opaque,
        onTap: _addTransaction,
        child: Container(
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
          child: Row(
            children: [
              Expanded(
                child: Text('خرید و فروش دارایی', style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10)),
              ),
              _arrow(p, 'add'),
            ],
          ),
        ),
      );
}
