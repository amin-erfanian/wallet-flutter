// Port of components/general/contact-chip.vue: a contact's icon (in its
// colour) and name in a small outlined chip.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

class ContactChip extends StatelessWidget {
  const ContactChip({super.key, required this.contact});

  final Map<String, dynamic> contact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
      decoration: BoxDecoration(
        border: Border.all(color: p['border-10']),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(contact['color'] as String?)),
            child: BaseIcon('${contact['icon']}', size: 16, color: const Color(0xFFFAFAFA)),
          ),
          SizedBox(width: space(1)),
          Text('${contact['name'] ?? ''}', style: PoolatoTypography.bodySmall.copyWith(color: p['text-on-main-10'])),
        ],
      ),
    );
  }
}
