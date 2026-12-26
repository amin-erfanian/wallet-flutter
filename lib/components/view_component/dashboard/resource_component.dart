// Port of components/view-component/dashboard/resource.component.vue: a small
// wallet card (icon on its colour, name, balance + currency).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../common/base/base_icon.dart';

class ResourceCard extends ConsumerWidget {
  const ResourceCard({
    super.key,
    required this.name,
    required this.currentBalance,
    required this.currency,
    this.color,
    this.icon = 'credit-card',
  });

  final String name;
  final Object? currentBalance;
  final String currency;
  final String? color;
  final String icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    // a toman wallet shows rial when rial is the main currency, and back
    final shownBalance = ref.watch(mainCurrencyProvider).toMainUnit(currentBalance, currency);
    return Container(
      constraints: const BoxConstraints(minWidth: 120, minHeight: 84),
      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(5)),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.r3x),
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                key: ValueKey(color),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(color)),
                child: BaseIcon(icon, key: ValueKey(icon), size: 18, color: p.textOnMinor10),
              ),
              SizedBox(width: space(2)),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10),
                ),
              ),
            ],
          ),
          SizedBox(height: space(1)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  formatNumberWithCommas(shownBalance.amount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10),
                ),
              ),
              SizedBox(width: space(1)),
              Opacity(
                opacity: 0.65,
                child: Text('${shownBalance.currency ?? ''}', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
