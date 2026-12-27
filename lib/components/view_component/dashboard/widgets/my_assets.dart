// Port of components/view-component/dashboard/widgets/my-assets.vue: every
// asset with its unit price and what it's worth.
// Vue quirks kept: the `size` prop limits nothing.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../stores/assets/assets_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/is_premium_user_utilities.dart';
import '../../../../utilities/js_values.dart';
import 'widget_card.dart';

class MyAssetsWidget extends ConsumerStatefulWidget {
  const MyAssetsWidget({super.key, this.onOpenActions});

  final ValueChanged<String>? onOpenActions;

  @override
  ConsumerState<MyAssetsWidget> createState() => _MyAssetsWidgetState();
}

class _MyAssetsWidgetState extends ConsumerState<MyAssetsWidget> {
  @override
  void initState() {
    super.initState();
    final store = ref.read(assetsProvider.notifier);
    ref.listenManual(assetsProvider.select((s) => s.assetsValue), (_, _) => store.getAssets());
    unawaited(store.getAssets());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sorted = ref.watch(assetsProvider.select((s) => s.sortedAssets));
    final assets = isPremiumUserSync() ? sorted : activeAssetsFirst(sorted);
    return WidgetCard(
      widgetKey: 'my-assets',
      title: 'دارایی‌های من',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'assets',
      onOpenActions: widget.onOpenActions,
      child: assets.isEmpty
          ? const WidgetNoContent(icon: 'assets', text: 'هیچ دارایی ثبت نکردید!')
          : Column(
              children: [
                for (final (index, asset) in assets.indexed) _row(p, asset, isLast: index == assets.length - 1),
              ],
            ),
    );
  }

  Widget _row(PoolatoColors p, Rec asset, {required bool isLast}) {
    final main = ref.watch(mainCurrencyProvider);
    final currency = '${main.mainCurrency?['name'] ?? ''}';
    final count = assetNumber(asset['count']);
    final price = assetNumber(asset['priceInIRT']);

    Widget line(String text, TextStyle style) =>
        Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: style);

    return Container(
      key: ValueKey('dashboard-asset-${asset['id']}'),
      constraints: const BoxConstraints(minHeight: 60),
      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
      decoration: BoxDecoration(border: isLast ? null : Border(bottom: BorderSide(color: p.border10))),
      child: Row(
        spacing: space(2),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: space(1),
              children: [
                line(
                  '${formatAssetSize(count)} ${jsTruthy(asset['unit']) ? asset['unit'] : 'واحد'} '
                  '${jsTruthy(asset['name']) ? asset['name'] : asset['key']}',
                  PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                ),
                line(
                  price != 0
                      ? '(هر واحد ${formatUnitPrice(main.convertToMainCurrency(price, 'تومان'))} $currency)'
                      : 'قیمت واحد دریافت نشده',
                  PoolatoTypography.bodySmall.copyWith(color: price != 0 ? p.textOnMain30 : p.warning),
                ),
              ],
            ),
          ),
          // a very large amount shrinks instead of pushing the name out
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: space(1),
                children: [
                  Text(
                    price != 0
                        ? '${formatWholeAmount(main.convertToMainCurrency(price * count, 'تومان'))} $currency'
                        : '-',
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain10),
                  ),
                  Text('کل دارایی', style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain20)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
