// Port of components/view-component/dashboard/widgets/favorite-currencies.vue:
// the favorite rates in their order on the rates page, and a button that
// updates the prices.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../stores/assets/assets_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../../general/change_badge.dart';
import '../../../general/price_refresh.dart';
import 'widget_card.dart';

class FavoriteCurrenciesWidget extends ConsumerStatefulWidget {
  const FavoriteCurrenciesWidget({super.key, this.onOpenActions});

  final ValueChanged<String>? onOpenActions;

  @override
  ConsumerState<FavoriteCurrenciesWidget> createState() => _FavoriteCurrenciesWidgetState();
}

class _FavoriteCurrenciesWidgetState extends ConsumerState<FavoriteCurrenciesWidget>
    with PriceRefresh<FavoriteCurrenciesWidget> {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final currencies = ref.watch(assetsProvider.select((s) => s.favoriteAssets));
    return WidgetCard(
      widgetKey: 'favorite-currencies',
      routeLabel: 'ویرایش و افزودن..',
      routeName: 'currency',
      onOpenActions: widget.onOpenActions,
      titleWidget: Row(
        spacing: space(2),
        children: [
          Flexible(
            child: Text('نرخ ارزهای مورد علاقه',
                style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10)),
          ),
          GestureDetector(
            key: const ValueKey('favorite-currencies-refresh'),
            behavior: HitTestBehavior.opaque,
            onTap: updatePrices,
            child: Container(
              padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(1)),
              decoration: BoxDecoration(color: priceRefreshColor(p), borderRadius: BorderRadius.circular(space(1))),
              child: Text(
                isUpdatingPrices ? 'بروز رسانی ...' : 'بروز رسانی',
                style: PoolatoTypography.bodySmall.copyWith(color: const Color(0xFFFAFAFA)),
              ),
            ),
          ),
        ],
      ),
      child: currencies.isEmpty
          ? const WidgetNoContent(icon: 'coin', text: 'هیچ ارز مورد علاقه‌ای ثبت نکرده‌اید!')
          : Column(
              children: [
                for (final (index, currency) in currencies.indexed)
                  _row(p, currency, isLast: index == currencies.length - 1),
              ],
            ),
    );
  }

  Widget _row(PoolatoColors p, Rec currency, {required bool isLast}) {
    final main = ref.watch(mainCurrencyProvider);
    final inUsdt = assetNumber(currency['priceInUSDT']);
    final inToman = assetNumber(currency['priceInIRT']);
    final style = PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30);
    final price = '${formatUnitPrice(main.convertToMainCurrency(inToman, 'تومان'))} '
        '${main.mainCurrency?['name'] ?? ''}';
    return Container(
      key: ValueKey('dashboard-currency-${currency['key']}'),
      constraints: const BoxConstraints(minHeight: 60),
      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
      decoration: BoxDecoration(border: isLast ? null : Border(bottom: BorderSide(color: p.border10))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(1),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${jsTruthy(currency['name']) ? currency['name'] : currency['key']}',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                ),
              ),
              ChangeBadge(changeValue: currency['change24h']),
            ],
          ),
          if (inUsdt != 0)
            Row(
              spacing: space(2),
              children: [
                Text('USDT', style: style.copyWith(fontFamily: 'sans-serif')),
                Text(formatUnitPrice(inUsdt), style: style.copyWith(fontFamily: 'sans-serif')),
                if (inToman != 0)
                  Flexible(
                    child: Text('($price)', maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: style),
                  ),
              ],
            )
          else
            Text(
              inToman != 0 ? price : 'قیمت واحد دریافت نشده',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: inToman != 0 ? style : style.copyWith(color: p.warning),
            ),
        ],
      ),
    );
  }
}
