// Port of base-sheet-header.vue: back arrow (right side in RTL), title, optional corner.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'base_icon.dart';

class BaseSheetHeader extends StatelessWidget {
  const BaseSheetHeader({super.key, required this.title, this.onBack, this.corner});
  final String title;
  final VoidCallback? onBack;
  final Widget? corner;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      color: p.surface,
      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'بازگشت',
            child: GestureDetector(
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(child: BaseIcon('arrow-right', size: 24, color: p.textOnMain10)),
              ),
            ),
          ),
          SizedBox(width: space(2)),
          Text(title, style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10, fontWeight: FontWeight.w700)),
          if (corner != null) ...[const Spacer(), corner!],
        ],
      ),
    );
  }
}
