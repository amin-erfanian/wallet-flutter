// The secondary header of resource-, multi-resource- and category-selection:
// "manage" (edit icon + label) on one side, back (arrow-left) or close
// (close-circle) on the other.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../common/base/base_icon.dart';

const Color _white = Color(0xFFFAFAFA);

class SelectionHeader extends StatelessWidget {
  const SelectionHeader({
    super.key,
    required this.manageLabel,
    required this.onManage,
    required this.onBack,
    this.hasBack = true,
  });

  final String manageLabel;
  final VoidCallback onManage;
  final VoidCallback onBack;
  final bool hasBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: context.palette.secondary,
      padding: EdgeInsets.all(space(5)),
      child: Row(
        children: [
          GestureDetector(
            key: const ValueKey('selection-manage'),
            behavior: HitTestBehavior.opaque,
            onTap: onManage,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BaseIcon('edit', size: 18, color: _white),
                SizedBox(width: space(1)),
                Text(manageLabel, style: PoolatoTypography.bodySmall.copyWith(color: _white)),
              ],
            ),
          ),
          const Spacer(),
          Semantics(
            button: true,
            label: hasBack ? 'بازگشت' : 'بستن',
            child: GestureDetector(
              key: const ValueKey('selection-back'),
              behavior: HitTestBehavior.opaque,
              onTap: onBack,
              // the button is on the left side here
              child: Transform.flip(
                flipX: hasBack,
                child: BaseIcon(hasBack ? 'back' : 'close-circle', size: 26, color: _white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A list row: the item's icon on its colour in a 32px circle, the name,
/// and (optionally) an arrow.
class SelectionRow extends StatelessWidget {
  const SelectionRow({
    super.key,
    required this.icon,
    required this.colorName,
    required this.name,
    this.onTap,
    this.trailing,
  });

  final String icon;
  final Object? colorName;
  final String name;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: p.surfaceContainer,
        padding: EdgeInsets.symmetric(horizontal: space(6), vertical: space(3)),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon('$colorName')),
              child: BaseIcon(icon, size: 20, color: p.textOnMinor10),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
