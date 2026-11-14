// Placeholder for views/intro/main-currency.vue (needs currencies-bottom-sheet, Phase 4).
// Keeps the step, heading and next/back so the intro flow works end to end.
import 'package:flutter/material.dart';

import '../../components/common/base/base_button.dart';
import '../../theme/poolato_colors.dart';
import 'intro_view.dart';

class IntroCurrency extends StatelessWidget {
  const IntroCurrency({super.key, required this.onNext, required this.onBack});
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IntroStepScaffold(
      heading: 'واحد پولی اصلی',
      actions: [
        BaseButton(isBlock: true, backgroundColor: p.secondary, onPressed: onBack, child: const Text('قبلی')),
        BaseButton(isBlock: true, onPressed: onNext, child: const Text('بعدی')),
      ],
      body: const SizedBox(height: 120),
    );
  }
}
