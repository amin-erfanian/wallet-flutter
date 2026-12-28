// Port of views/intro/reminder.vue: the intro's reminder step. The daily
// reminders to record the day's transactions, and a note that items with a
// due date have reminders of their own.
import 'package:flutter/material.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/view_component/reminder/reminders_field.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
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
      body: Padding(
        padding: EdgeInsets.only(top: space(4)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DailyRemindersCard(),
            SizedBox(height: space(3)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space(2)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: BaseIcon('info-circle.outline', size: 20, color: p.primary),
                  ),
                  SizedBox(width: space(2)),
                  Expanded(
                    child: Text(
                      'قسط، چک، بدهی و یادداشت‌ها که سررسید دارند، یادآور خودشان را دارند. موقع ثبت هرکدام می‌توانید برایش یادآور بگذارید.',
                      style: PoolatoTypography.bodySmall.copyWith(height: 24 / 12, color: p.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
