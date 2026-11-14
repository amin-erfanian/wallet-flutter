// Placeholder for views/intro/reminder.vue (needs notifications, Phase 9).
// Keeps the step, heading and next/back so the intro flow works end to end.
import 'package:flutter/material.dart';

import '../../components/common/base/base_button.dart';
import '../../theme/poolato_colors.dart';
import 'intro_view.dart';

class IntroReminder extends StatelessWidget {
  const IntroReminder({super.key, required this.onNext, required this.onBack});
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IntroStepScaffold(
      heading: 'تنظیم یادآور',
      actions: [
        BaseButton(isBlock: true, backgroundColor: p.secondary, onPressed: onBack, child: const Text('قبلی')),
        BaseButton(isBlock: true, onPressed: onNext, child: const Text('بعدی')),
      ],
      body: const SizedBox(height: 120),
    );
  }
}
