// Port of views/intro/greetings.vue
import 'package:flutter/material.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import 'intro_view.dart';

class IntroGreetings extends StatelessWidget {
  const IntroGreetings({super.key, required this.onNext});
  final VoidCallback onNext;

  static const _options = [
    ('chart', 'نمایش نمودار دخل و خرج', 'برای بررسی و مقایسه تراکنش‌ها تو بازه‌های زمانی مختلف و مدیریت بهتر'),
    ('budget', 'بودجه بندی ماهانه', 'برای برنامه ریزی خرج‌هایی که میخوای این ماه داشته باشی'),
    ('loan', 'افزودن و یادآوری اقساط', 'برای اینکه تسهیلات بانکیت رو اضافه کنی و با یادآوری هیچ وقت پرداخت رو فراموش نکنی'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IntroStepScaffold(
      heading: 'به نرم افزار پولاتو خوش اومدی',
      actions: [BaseButton(isBlock: true, onPressed: onNext, child: const Text('بعدی'))],
      body: Padding(
        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(6)),
        child: Column(
          children: [
            for (final (icon, title, description) in _options)
              Padding(
                padding: EdgeInsets.all(space(4)),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: p.surfaceContainer, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: BaseIcon(icon, size: 24, color: p.primary),
                    ),
                    SizedBox(width: space(4)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                          Text(description, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                        ],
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
