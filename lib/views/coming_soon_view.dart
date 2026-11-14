// Port of views/coming-soon-view.vue. Also the placeholder for screens whose
// phase has not been migrated yet (shows the route title).
import 'package:flutter/material.dart';

import '../theme/poolato_colors.dart';
import '../theme/typography.dart';

class ComingSoonView extends StatelessWidget {
  const ComingSoonView({super.key, this.title});
  final String? title;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.palette.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Text(title!, style: PoolatoTypography.vTitleMedium.copyWith(color: context.palette.textOnMain20)),
            SizedBox(height: space(2)),
            Text('به زودی اضافه میشه! 😉', style: PoolatoTypography.bodyMedium.copyWith(color: context.palette.textOnMain30)),
          ],
        ),
      ),
    );
  }
}
