// Port of views/tools/currency/rate-row.vue: one rate: its name and 24h
// change, its price, and the favorite star.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/general/change_badge.dart';
import '../../../composables/use_main_currency.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';

class RateRow extends ConsumerWidget {
  const RateRow({super.key, required this.asset, this.isFavorite = false, this.dragHandle, this.onOpenOptions});

  final Rec asset;
  final bool isFavorite;

  /// wraps the drag handle, shown for the favorites in their own order
  final Widget Function(Widget handle)? dragHandle;

  /// the user's own assets have an edit/delete menu
  final VoidCallback? onOpenOptions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final key = '${asset['key'] ?? ''}';
    final price = assetNumber(asset['priceInIRT']);
    // a user's own asset (a CUSTOM- key) has no price until they set one
    final hasPrice = !(key.startsWith('CUSTOM-') && price == 0);
    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);

    Widget round(String id, String label, Widget icon, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: ValueKey('$id-$key'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainerLowest),
              child: icon,
            ),
          ),
        );

    return Row(
      spacing: space(3),
      children: [
        if (dragHandle != null) dragHandle!(BaseIcon('drag', size: 22, color: p.textOnMain30)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Row(
                spacing: space(2),
                children: [
                  Flexible(
                    child: Text('${asset['name'] ?? ''}',
                        style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                  ),
                  ChangeBadge(changeValue: asset['change24h']),
                ],
              ),
              if (asset['category'] == 'crypto') Text(key.toUpperCase(), style: muted),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 2,
          children: [
            Text.rich(
              TextSpan(children: [
                if (hasPrice) ...[
                  TextSpan(text: formatUnitPrice(main.convertToMainCurrency(price, 'تومان'))),
                  TextSpan(
                    text: ' ${main.mainCurrency?['name'] ?? ''}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                  ),
                ] else
                  const TextSpan(text: '-'),
              ]),
              softWrap: false,
              style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface),
            ),
            if (jsTruthy(asset['priceInUSDT']))
              Text('${jsNumberToString(asset['priceInUSDT'] as Object)} USDT',
                  textDirection: TextDirection.ltr, softWrap: false, style: muted),
          ],
        ),
        round(
          'rate-star',
          isFavorite ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
          BaseIcon(isFavorite ? 'star-fill' : 'star-outline',
              key: ValueKey(isFavorite), size: 18, color: isFavorite ? p.warning : p.onSurfaceVariant),
          () async {
            try {
              await ref.read(assetsProvider.notifier).updateAssetFavorite(key, !isFavorite);
            } catch (error) {
              debugPrint('Error updating favorite status: $error');
            }
          },
        ),
        if (onOpenOptions != null)
          round('rate-options', 'گزینه‌ها: ویرایش، حذف', BaseIcon('dots', size: 18, color: p.onSurfaceVariant),
              onOpenOptions!),
      ],
    );
  }
}
