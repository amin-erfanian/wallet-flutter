// Port of views/tools/premium/premium.vue
import 'package:flutter/material.dart';

import '../../../components/common/base/base_return_header.dart';
import '../../../layout/page_layout.dart';
import 'premium_content.dart';

class PremiumView extends StatelessWidget {
  const PremiumView({super.key});

  @override
  Widget build(BuildContext context) => PageLayout(
        header: const BaseReturnHeader(title: 'خرید اکانت ویژه', returnPath: '/tools'),
        builder: (context, insets) => PremiumContent(insets: insets),
      );
}
