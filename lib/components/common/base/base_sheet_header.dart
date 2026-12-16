// Port of base-sheet-header.vue: back arrow (right side in RTL), title, optional corner.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'base_icon.dart';

class BaseSheetHeader extends StatelessWidget {
  const BaseSheetHeader({
    super.key,
    required this.title,
    this.onBack,
    this.corner,
    this.backgroundColor,
  });
  final String title;
  final VoidCallback? onBack;
  final Widget? corner;

  /// `--sheet-header-background`: a page on another surface sets it to match;
  /// defaults to surface.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      color: backgroundColor ?? p.surface,
      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'بازگشت',
            child: GestureDetector(
              key: const ValueKey('sheet-back'),
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(child: BaseIcon('arrow-right', size: 24, color: p.textOnMain10)),
              ),
            ),
          ),
          SizedBox(width: space(2)),
          Text(title, style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          if (corner != null) ...[const Spacer(), corner!],
        ],
      ),
    );
  }
}
