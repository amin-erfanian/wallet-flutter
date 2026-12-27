// Port of views/tools/assets/select-active-asset.vue: once the premium plan
// ended, picks the two assets that stay usable (buying and selling); the
// rest only keep their prices.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../composables/use_main_currency.dart';
import '../../../modules/event_bus/event_bus.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/is_premium_user_utilities.dart';
import '../../../utilities/js_values.dart';

Future<void> showSelectActiveAsset(BuildContext context) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      title: 'انتخاب دارایی‌های فعال',
      builder: (_) => const SelectActiveAsset(),
    );

const List<String> _phrases = [
  'شما می‌تونین با انتخاب دو دارایی از بین دارایی‌های خود، آنها را به صورت فعال نگه دارید.',
  'قابلیت خرید و فروش دارایی تنها بر روی دارایی‌های فعال، و بروز رسانی قیمت‌ها بر روی تمامی دارایی‌های شما اعمال می‌شود.',
  'دارایی‌های فعال انتخابی تا زمان تهیه اشتراک مجدد قابل تغییر نیستند.',
];

class SelectActiveAsset extends ConsumerStatefulWidget {
  const SelectActiveAsset({super.key});

  @override
  ConsumerState<SelectActiveAsset> createState() => _SelectActiveAssetState();
}

class _SelectActiveAssetState extends ConsumerState<SelectActiveAsset> {
  final List<Object?> _selectedAssetIds = [];
  bool _isSaving = false;
  bool _isSaveComplete = false;

  void _toggle(Object? id) => setState(() {
        // Select (only if less than 2)
        if (!_selectedAssetIds.remove(id) && _selectedAssetIds.length < 2) _selectedAssetIds.add(id);
      });

  Future<void> _submit() async {
    if (_selectedAssetIds.length != 2 || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(assetsProvider.notifier).setActiveAssets(_selectedAssetIds);
      if (!mounted) return;
      setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sorted = ref.watch(assetsProvider.select((s) => s.sortedAssets));
    final assets = isPremiumUserSync() ? sorted : activeAssetsFirst(sorted);
    final small = PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30);
    return Padding(
      padding: EdgeInsets.fromLTRB(space(6), space(6), space(6), space(8)),
      child: Column(
        children: [
          // the text scrolls with the cards, so small screens keep the buttons
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: space(3),
                children: [
                  Text(
                    'اشتراک پولاتو پلاس شما به پایان رسیده!',
                    textAlign: TextAlign.center,
                    style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10),
                  ),
                  for (final phrase in _phrases)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // list-style: circle
                        Container(
                          width: 6,
                          height: 6,
                          margin: EdgeInsetsDirectional.only(top: 7, start: space(2), end: space(2)),
                          decoration:
                              BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.textOnMain30)),
                        ),
                        Expanded(child: Text(phrase, textAlign: TextAlign.justify, style: small)),
                      ],
                    ),
                  SizedBox(height: space(1)),
                  for (final asset in assets) _card(p, asset),
                ],
              ),
            ),
          ),
          SizedBox(height: space(4)),
          BaseButton(
            key: const ValueKey('active-assets-submit'),
            isBlock: true,
            backgroundColor: p.secondary,
            isLoading: _isSaving,
            disabled: _selectedAssetIds.length != 2,
            loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
            onPressed: _submit,
            child: const Text('ثبت دارایی‌های فعال'),
          ),
          SizedBox(height: space(4)),
          BaseButton(
            isBlock: true,
            onPressed: () => eventBus.publish(AppEvents.premiumPurchase),
            child: const Text('تهیه اشتراک پولاتو پلاس'),
          ),
        ],
      ),
    );
  }

  Widget _card(PoolatoColors p, Rec asset) {
    final main = ref.watch(mainCurrencyProvider);
    final isSelected = _selectedAssetIds.contains(asset['id']);
    final count = assetNumber(asset['count']);
    final price = assetNumber(asset['priceInIRT']);
    return GestureDetector(
      key: ValueKey('active-asset-${asset['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggle(asset['id']),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
        decoration: BoxDecoration(
          color: isSelected ? p.secondary.withValues(alpha: 0.05) : p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(2)),
          border: Border.all(width: 2, color: isSelected ? p.secondary : Colors.transparent),
        ),
        child: Row(
          spacing: space(2),
          children: [
            Expanded(
              child: Row(
                spacing: space(2),
                children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [
                        if (count != 0)
                          TextSpan(
                            text: '${jsNumberToString(count)} ${jsTruthy(asset['unit']) ? asset['unit'] : 'واحد'} ',
                            style: TextStyle(color: p.textOnMain20),
                          ),
                        TextSpan(text: '${asset['name'] ?? ''}'),
                      ]),
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      price != 0
                          ? '(${formatNumberWithCommas(main.convertToMainCurrency(price, 'تومان') * count)} '
                              '${main.mainCurrency?['name'] ?? ''})'
                          : 'قیمت واحد دریافت نشده',
                      style: PoolatoTypography.bodySmall.copyWith(color: price != 0 ? p.textOnMain30 : p.warning),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.secondary),
                child: BaseIcon('tick', size: 16, color: p.textOnMinor10),
              ),
          ],
        ),
      ),
    );
  }
}
