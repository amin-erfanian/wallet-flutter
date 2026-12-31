// Port of components/view-component/dashboard/resource-carousel.component.vue:
// the wallets as cards in a carousel, then "کیف پول جدید".
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../common/base/base_carousel.dart';
import '../../common/base/base_icon.dart';
import 'credit_resource_component.dart';
import 'resource_component.dart';

class ResourceCarousel extends StatelessWidget {
  const ResourceCarousel({super.key, required this.resourceList, this.onCreateResource, this.onResourceTap});

  final List<Map<String, dynamic>> resourceList;

  /// create:resource
  final VoidCallback? onCreateResource;

  /// click:resource
  final ValueChanged<Map<String, dynamic>>? onResourceTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: space(6)),
      child: BaseCarousel<Map<String, dynamic>>(
        items: resourceList,
        // as wide as its amounts need
        isWide: isCreditWallet,
        itemBuilder: (context, resource) => GestureDetector(
          key: ValueKey('carousel-resource-${resource['id']}'),
          onTap: () => onResourceTap?.call(resource),
          child: isCreditWallet(resource)
              ? CreditResourceCard(wallet: resource)
              : ResourceCard(
                  name: '${resource['name'] ?? ''}',
                  currency: '${resource['currency'] ?? ''}',
                  currentBalance: resource['currentBalance'],
                  color: resource['color'] as String?,
                  icon: '${resource['icon'] ?? 'credit-card'}',
                ),
        ),
        addItem: GestureDetector(
          key: const ValueKey('carousel-add-resource'),
          onTap: onCreateResource,
          child: Container(
            constraints: const BoxConstraints(minHeight: 84, minWidth: 160),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p['container-background'].withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BaseIcon('add-circle', size: 28, color: Color(0xFFFAFAFA)),
                SizedBox(width: space(2)),
                Text('کیف پول جدید', style: PoolatoTypography.caption.copyWith(color: const Color(0xFFFAFAFA))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
