// Port of components/shared/commission-type-bottom-sheet.component.vue: the
// transfer types commissions are calculated by. Completes with the picked key.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/transfer_fee_utilities.dart';
import '../common/base/base_bottom_sheet.dart';
import 'selectable_tile.dart';

Future<String?> showCommissionTypeBottomSheet(BuildContext context, {String selectedType = 'card'}) {
  return showPoolatoSheet<String>(
    context,
    mutedHandle: true,
    builder: (_) => CommissionTypeBottomSheet(selectedType: selectedType),
  );
}

class CommissionTypeBottomSheet extends StatelessWidget {
  const CommissionTypeBottomSheet({super.key, this.selectedType = 'card'});

  final String selectedType;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle('نوع انتقال'),
          SizedBox(height: space(6)),
          for (final type in TRANSFER_FEE_TYPES) ...[
            if (type != TRANSFER_FEE_TYPES.first) SizedBox(height: space(3)),
            SelectableTile(
              key: ValueKey('commission-type-${type.key}'),
              selected: type.key == selectedType,
              onTap: () => Navigator.of(context).pop(type.key),
              child: Row(
                children: [
                  Expanded(
                    child: Text(type.label, style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface)),
                  ),
                  if (type.key == selectedType) const SelectedCheck(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
