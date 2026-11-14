// Port of views/tools/premium/premium.vue
import 'package:flutter/material.dart';

import '../../../components/common/base/base_return_header.dart';
import 'premium_content.dart';

class PremiumView extends StatelessWidget {
  const PremiumView({super.key});

  @override
  Widget build(BuildContext context) => const Column(
        children: [
          BaseReturnHeader(title: 'خرید اکانت ویژه', returnPath: '/tools'),
          Expanded(child: PremiumContent()),
        ],
      );
}
