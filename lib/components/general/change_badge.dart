// Port of components/general/change-badge.vue: a rate's 24h change in
// percent, green or red; '-' without one.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/data_convertor_utilities.dart' show jsNumberToString;
import '../../utilities/js_values.dart';

class ChangeBadge extends StatelessWidget {
  const ChangeBadge({super.key, required this.changeValue});

  final Object? changeValue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final change = jsNumber(changeValue);
    final hasChange = jsTruthy(change);
    final kind = change < 0 ? 'minus' : 'plus';
    return Container(
      padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(1)),
      decoration: BoxDecoration(
        color: hasChange ? p['change-$kind-bg'] : p.border10,
        borderRadius: BorderRadius.circular(space(1)),
      ),
      child: DefaultTextStyle.merge(
        softWrap: false,
        style: PoolatoTypography.bodySmall.copyWith(color: hasChange ? p['change-$kind-color'] : p.textOnMain10),
        child: hasChange
            ? Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [const Text('%'), Text(jsNumberToString(change.abs()))],
              )
            : const Text(' - '),
      ),
    );
  }
}
