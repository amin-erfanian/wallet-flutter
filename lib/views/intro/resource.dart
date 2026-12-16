// Port of views/intro/resource.vue: why a wallet is needed, then an "add
// wallet" card (the add-resource flow) or, once there is one, the first
// wallet. شروع is enabled once a wallet exists.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/view_component/dashboard/resource_component.dart';
import '../../stores/resource/resource_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../add_resource/add_resource_view.dart';
import 'intro_view.dart';

class IntroResource extends ConsumerWidget {
  const IntroResource({super.key, required this.onNext, required this.onBack});
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final resourceList = ref.watch(resourceProvider.select((s) => s.resourceList));
    final hasNoResources = resourceList.isEmpty;

    return IntroStepScaffold(
      heading: 'برای انجام تراکنش مالی باید حداقل یک کیف پول داشته باشی تا از اون به عنوان '
          'منبع خرج یا درآمد استفاده کنی',
      headingAlign: TextAlign.justify,
      actions: [
        BaseButton(isBlock: true, backgroundColor: p.secondary, onPressed: onBack, child: const Text('قبلی')),
        BaseButton(
          key: const ValueKey('intro-resource-next'),
          isBlock: true,
          disabled: hasNoResources,
          onPressed: onNext,
          child: const Text('شروع'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(6)),
            child: Padding(
              padding: EdgeInsets.all(space(4)),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainer),
                    child: BaseIcon('wallet', size: 24, color: p.primary),
                  ),
                  SizedBox(width: space(4)),
                  Expanded(
                    child: Text(
                      'این کیف پول میتونه پول‌های نقد یا یکی از کارت‌های بانکیت باشه',
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(8)),
            child: hasNoResources ? _addResource(context, ref, p) : _existingResource(resourceList.first),
          ),
        ],
      ),
    );
  }

  Widget _addResource(BuildContext context, WidgetRef ref, PoolatoColors p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('با کلیک روی دکمه پایین اولین کیف پول خودتو اضافه کن'),
        SizedBox(height: space(2)),
        GestureDetector(
          key: const ValueKey('intro-add-resource'),
          onTap: () => showAddResourceFlow(context, ref),
          child: Container(
            padding: EdgeInsets.all(space(4)),
            decoration: BoxDecoration(
              color: p.surfaceContainer,
              borderRadius: BorderRadius.circular(space(2)),
              boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'افزودن کیف پول جدید',
                    style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                  ),
                ),
                SizedBox(width: space(4)),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.background, borderRadius: BorderRadius.circular(space(2))),
                  child: BaseIcon('add', size: 20, color: p.textOnMain10),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _existingResource(Map<String, dynamic> resource) {
    return Center(
      child: ResourceCard(
        name: '${resource['name'] ?? ''}',
        currency: '${resource['currency'] ?? ''}',
        currentBalance: resource['currentBalance'],
        color: resource['color'] as String?,
        icon: '${resource['icon'] ?? 'credit-card'}',
      ),
    );
  }
}
