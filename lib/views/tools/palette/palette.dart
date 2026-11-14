// Port of views/tools/palette/palette.vue: display mode + 6 color palettes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_choice.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/palette_tokens.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class PaletteView extends ConsumerWidget {
  const PaletteView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final notifier = ref.read(userProvider.notifier);
    final mode = user.currentTheme;

    BoxDecoration card() => BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(4)),
          boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
        );

    Widget themeItem(String value, String label, {bool last = false}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => notifier.setTheme(value),
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
            decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.border10))),
            child: Row(
              children: [
                Expanded(child: Text(label, style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain20))),
                BaseRadio<String>(value: value, groupValue: user.theme, onChanged: notifier.setTheme, child: const SizedBox()),
              ],
            ),
          ),
        );

    Widget paletteItem(String key) {
      final colors = seasonalPalettes[key]![mode]!;
      final selected = user.palette == key;
      return GestureDetector(
        onTap: () => notifier.setPalette(key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          constraints: const BoxConstraints(minHeight: 160),
          padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(3)),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border.all(color: p.border10, width: 6),
            borderRadius: BorderRadius.circular(space(3)),
          ),
          child: Column(
            children: [
              // RTL flex-end = left, flex-start = right
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FractionallySizedBox(
                  widthFactor: 0.75,
                  child: Container(height: 32, decoration: BoxDecoration(color: colors['primary'], borderRadius: BorderRadius.circular(space(3)))),
                ),
              ),
              SizedBox(height: space(3)),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: 0.75,
                  child: Container(height: 32, decoration: BoxDecoration(color: colors['secondary'], borderRadius: BorderRadius.circular(space(3)))),
                ),
              ),
              SizedBox(height: space(3)),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? p.primary : p.border10, width: 2),
                ),
                alignment: Alignment.center,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: selected ? 1 : 0,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? p.primary : p.border10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final title = PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10);

    return Column(
      children: [
        const BaseReturnHeader(title: 'تنظیم زمینه', returnPath: '/tools'),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: ListView(
                padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
                children: [
                  Container(
                    padding: EdgeInsets.all(space(4)),
                    decoration: card(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('حالت نمایش', style: title),
                        SizedBox(height: space(3)),
                        themeItem('dark', 'حالت شب'),
                        themeItem('light', 'حالت روز'),
                        themeItem('system', 'بر اساس حالت گوشی', last: true),
                      ],
                    ),
                  ),
                  SizedBox(height: space(5)),
                  Container(
                    padding: EdgeInsets.all(space(4)),
                    decoration: card(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('زمینه رنگی برنامه', style: title),
                        SizedBox(height: space(3)),
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 16,
                          childAspectRatio: 0.85,
                          children: [for (final key in paletteNames) paletteItem(key)],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
