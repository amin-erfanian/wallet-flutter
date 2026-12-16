// Port of views/intro/main-currency.vue: picks the main currency (تومان /
// ریال) with the currencies sheet, plus what the main currency is for.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/shared/currencies_bottom_sheet_component.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import 'intro_view.dart';

class IntroCurrency extends ConsumerWidget {
  const IntroCurrency({super.key, required this.onNext, required this.onBack});
  final VoidCallback onNext;
  final VoidCallback onBack;

  Future<void> _openCurrencySelection(BuildContext context, WidgetRef ref) async {
    final currency = await showCurrenciesBottomSheet(context, mainOnly: true, title: 'انتخاب واحد پولی اصلی');
    if (currency != null) ref.read(userProvider.notifier).setCurrency(currency);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final defaultCurrency = ref.watch(userProvider).currency;
    final name = '${defaultCurrency['name'] ?? ''}';
    final infoStyle = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10);

    return IntroStepScaffold(
      heading: 'واحد پولی اصلی',
      actions: [
        BaseButton(isBlock: true, backgroundColor: p.secondary, onPressed: onBack, child: const Text('قبلی')),
        BaseButton(isBlock: true, onPressed: onNext, child: const Text('بعدی')),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const ValueKey('intro-currency'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _openCurrencySelection(context, ref),
            child: Container(
              padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(5)),
              decoration: BoxDecoration(
                color: p.surfaceContainer,
                borderRadius: BorderRadius.circular(space(4)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name.isNotEmpty ? name : 'انتخاب کنید',
                      style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain20),
                    ),
                  ),
                  SizedBox(width: space(3)),
                  BaseIcon('arrow-left', size: 24, color: p.textOnMain20),
                ],
              ),
            ),
          ),
          SizedBox(height: space(4)),
          Text('- واحد پولی اصلی، واحد پولی پیش فرض شما در بخش‌های مختلف می‌باشد.', style: infoStyle),
          SizedBox(height: space(1)),
          Text(
            '- همچنین این واحد برای نمایش هزینه‌های شما و با تبدیل ارزش سایر واحدها '
            'به آن، استفاده می‌شود.',
            style: infoStyle,
          ),
          SizedBox(height: space(1)),
          Text(
            '- شما همواره می‌توانید در بخش‌های مختلف برنامه از سایر واحد‌های پولی مثل '
            'دلار یا تتر نیز استفاده کنید.',
            style: infoStyle,
          ),
        ],
      ),
    );
  }
}
