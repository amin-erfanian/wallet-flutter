// Port of components/view-component/tools/resources/resource-type-bottom-sheet.vue.
// Picks the type of a new wallet (bank / cash / credit); completes with it, or null.
import 'package:flutter/material.dart';

import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';

const List<({String type, String label, String description})> resourceTypes = [
  (type: 'bank', label: 'بانکی', description: 'ثبت خودکار تراکنش‌ها از طریق پیامک بانک'),
  (type: 'cash', label: 'غیربانکی', description: 'پشتیبانی از انواع ارزهای غیر ریالی'),
  (type: 'credit', label: 'اعتباری', description: 'خرید ماهانه و اقساطی با اسنپ‌پی، دیجی‌پی و ...'),
];

Future<String?> showResourceTypeBottomSheet(BuildContext context, {String type = 'bank'}) {
  return showPoolatoSheet<String>(
    context,
    mutedHandle: true,
    builder: (_) => ResourceTypeBottomSheet(initialType: type),
  );
}

class ResourceTypeBottomSheet extends StatefulWidget {
  const ResourceTypeBottomSheet({super.key, this.initialType = 'bank'});

  final String initialType;

  @override
  State<ResourceTypeBottomSheet> createState() => _ResourceTypeBottomSheetState();
}

class _ResourceTypeBottomSheetState extends State<ResourceTypeBottomSheet> {
  late String _selectedType = widget.initialType;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selectedOption = resourceTypes.firstWhere((o) => o.type == _selectedType);

    return Container(
      color: p.surface,
      padding: EdgeInsets.fromLTRB(space(6), space(8), space(6), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'افزودن کیف پول',
            style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: space(4)),
          Text(
            'نوع کیف پول خود را انتخاب کنید',
            style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20),
          ),
          SizedBox(height: space(4)),
          for (var i = 0; i < resourceTypes.length; i++) ...[
            if (i > 0) SizedBox(height: space(3)),
            _option(p, resourceTypes[i]),
          ],
          SizedBox(height: space(4) + space(2)),
          BaseButton(
            key: const ValueKey('resource-type-submit'),
            isBlock: true,
            onPressed: () => Navigator.of(context).pop(_selectedType),
            child: Text('ساخت کیف پول ${selectedOption.label}'),
          ),
        ],
      ),
    );
  }

  Widget _option(PoolatoColors p, ({String type, String label, String description}) option) {
    final selected = _selectedType == option.type;
    const duration = Duration(milliseconds: 200);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: GestureDetector(
        key: ValueKey('resource-type-${option.type}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selectedType = option.type),
        child: AnimatedContainer(
          duration: duration,
          padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(5)),
          decoration: BoxDecoration(
            border: Border.all(color: selected ? p.primary : p.border10),
            borderRadius: BorderRadius.circular(Radii.r4x),
            // color-mix(primary 12%, container-background)
            color: selected ? Color.lerp(p.containerBackground, p.primary, 0.12) : p.surfaceContainer,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: space(1)),
                    Text(option.description, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20)),
                  ],
                ),
              ),
              SizedBox(width: space(4)),
              AnimatedContainer(
                duration: duration,
                width: 22,
                height: 22,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(width: 2, color: selected ? p.primary : p.textOnMain30),
                ),
                child: AnimatedScale(
                  duration: duration,
                  scale: selected ? 1 : 0,
                  child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: p.primary)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
