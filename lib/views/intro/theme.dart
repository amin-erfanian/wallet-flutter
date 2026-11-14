// Port of views/intro/theme.vue
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_choice.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import 'intro_view.dart';

class IntroTheme extends ConsumerWidget {
  const IntroTheme({super.key, required this.onNext, required this.onBack});
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final theme = ref.watch(userProvider).theme;
    void setTheme(String value) => ref.read(userProvider.notifier).setTheme(value);

    Widget option(String value, String image, String label) => Expanded(
          child: Column(
            children: [
              FractionallySizedBox(
                widthFactor: 0.9,
                child: GestureDetector(
                  onTap: () => setTheme(value),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: p.border10, width: 4),
                      borderRadius: BorderRadius.circular(space(6)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(image, fit: BoxFit.fitWidth),
                  ),
                ),
              ),
              SizedBox(height: space(2)),
              BaseRadio<String>(
                value: value,
                groupValue: theme,
                onChanged: setTheme,
                child: Text(label, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
              ),
            ],
          ),
        );

    return IntroStepScaffold(
      heading: 'انتخاب زمینه',
      actions: [
        BaseButton(isBlock: true, backgroundColor: p.secondary, onPressed: onBack, child: const Text('قبلی')),
        BaseButton(isBlock: true, onPressed: onNext, child: const Text('بعدی')),
      ],
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(6)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                option('light', 'assets/images/theme/light.png', 'زمینه روشن'),
                SizedBox(width: space(3)),
                option('dark', 'assets/images/theme/dark.png', 'زمینه تیره'),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(8)),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: BaseRadio<String>(
                value: 'system',
                groupValue: theme,
                onChanged: setTheme,
                child: Text('بر حسب تنظیمات دستگاه', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
