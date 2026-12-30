// Port of views/tools/assets/single-asset.vue: an asset's own page (route
// asset-detail, /tools/assets/:key). What it's worth and its unit price, its
// buys and sells (tapping one edits it), and buying or selling more. The
// header's ⋮ deletes it, and edits or deletes the user's own rate behind it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/change_badge.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../composables/use_main_currency.dart';
import '../../../layout/page_layout.dart';
import '../../../modules/event_bus/event_bus.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/assets/assets_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/due_sort_utilities.dart' show compareBy, compareNumbers, sortAlive;
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/is_premium_user_utilities.dart';
import '../../../utilities/js_values.dart';
import '../currency/rate_lists.dart' show RateCount, confirmDeleteCustomRate;
import 'asset_transaction_form.dart';
import 'custom_asset_value_form.dart';

num _dateOf(Rec transaction) {
  try {
    return jalaaliDateToComparable('${transaction['date']}');
  } catch (_) {
    return double.nan;
  }
}

class SingleAssetView extends ConsumerStatefulWidget {
  const SingleAssetView({super.key, required this.assetKey});

  final String assetKey;

  @override
  ConsumerState<SingleAssetView> createState() => _SingleAssetViewState();
}

class _SingleAssetViewState extends ConsumerState<SingleAssetView> {
  final bool _isPremium = isPremiumUserSync();

  bool get _isCustom => widget.assetKey.startsWith('CUSTOM');

  @override
  void initState() {
    super.initState();
    final store = ref.read(assetsProvider.notifier);
    // opened straight from a link, the assets may not be loaded yet
    if (ref.read(assetsProvider).myAssets.isEmpty) store.getAssets();
    store.getAssetTransactions();
  }

  // back to the assets, also when the page was opened directly
  void _goBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.goNamed(RouteNames.assets);
    }
  }

  Future<void> _openMenu(Rec asset, Rec? rate) async {
    final p = context.palette;
    final action = await showPoolatoSheet<String>(
      context,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) {
        Widget item(String key, String icon, String text, Color color) => GestureDetector(
              key: ValueKey('asset-menu-$key'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(sheetContext).pop(key),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(2)),
                child: Row(
                  spacing: space(3),
                  children: [
                    BaseIcon(icon, size: 22, color: color),
                    Expanded(child: Text(text, style: PoolatoTypography.bodyLarge.copyWith(color: color))),
                  ],
                ),
              ),
            );
        return Padding(
          padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), space(6)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isCustom) ...[
                item('edit-value', 'edit', 'ویرایش دارایی دلخواه', p.onSurface),
                item('delete-value', 'trash-bin', 'حذف دارایی دلخواه', p.error),
              ],
              item('delete', 'trash-bin', 'حذف دارایی و تراکنش‌هایش', p.error),
            ],
          ),
        );
      },
    );
    if (!mounted) return;
    if (action == 'edit-value' && rate != null) {
      await showEditAssetValue(context, rate);
      // the page closes after the modal does
    } else if (action == 'delete-value' && rate != null) {
      final isDeleted = await confirmDeleteCustomRate(context, ref, rate);
      if (isDeleted && mounted) _goBack();
    } else if (action == 'delete') {
      await _deleteAsset(asset);
    }
  }

  Future<void> _deleteAsset(Rec asset) async {
    final store = ref.read(assetsProvider.notifier);
    final isDeleted = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف دارایی ${asset['name'] ?? ''} اطمینان دارید؟',
      hint: 'این دارایی به همراه تمامی تراکنش‌های آن حذف می‌شود.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
      onConfirm: () => store.deleteAsset(asset),
    );
    if (isDeleted && mounted) _goBack();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(assetsProvider);
    final asset = state.myAssets.where((a) => a['key'] == widget.assetKey).firstOrNull;
    final rate = state.assetsValue.where((a) => a['key'] == widget.assetKey).firstOrNull;
    final hasName = jsTruthy(asset?['name']);

    final header = BaseReturnHeader(
      title: hasName ? '${asset!['name']}' : 'دارایی',
      onReturn: _goBack,
      appendCorner: asset == null
          ? null
          : BaseHeaderButton(
              key: const ValueKey('asset-detail-menu'),
              icon: 'dots',
              label: 'گزینه‌های بیشتر',
              onPressed: () => _openMenu(asset, rate),
            ),
    );
    if (asset == null) {
      return ColoredBox(
        color: p.surface,
        child: Column(
          children: [
            header,
            Padding(
              padding: EdgeInsets.only(top: space(16)),
              child: Text('این دارایی پیدا نشد.', style: TextStyle(fontFamily: kFontFamily, color: p.onSurfaceVariant)),
            ),
          ],
        ),
      );
    }

    // newest first
    final transactions = sortAlive(
      [for (final t in state.assetTransactions) if (t['assetValueKey'] == widget.assetKey) t],
      compareBy([
        (a, b) => compareNumbers(_dateOf(b), _dateOf(a)),
        (a, b) => '${b['createdAt'] ?? ''}'.compareTo('${a['createdAt'] ?? ''}'),
      ]),
    );
    final needsPremiumAccess = !_isPremium && state.sortedAssets.length > 2 && !jsTruthy(asset['isActive']);

    return PageLayout(
      header: header,
      builder: (context, insets) => Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(4)) + EdgeInsets.only(top: insets.top),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: space(3),
                children: [
                  _summary(p, asset, rate),
                  Padding(
                    padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
                    child: Row(
                      spacing: space(2),
                      children: [
                        Flexible(
                          child: Text('تاریخچه خرید و فروش',
                              style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                        ),
                        RateCount(transactions.length),
                      ],
                    ),
                  ),
                  if (transactions.isEmpty)
                    Container(
                      padding: EdgeInsets.all(space(4)),
                      decoration:
                          BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
                      child: Text(
                        'هنوز خرید و فروشی برای این دارایی ثبت نشده.',
                        textAlign: TextAlign.center,
                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                      ),
                    )
                  else
                    Column(
                      spacing: space(2),
                      children: [for (final transaction in transactions) _transaction(p, asset, transaction)],
                    ),
                ],
              ),
            ),
          ),
          // pinned under the content
          Padding(
            padding: EdgeInsets.fromLTRB(space(4), space(3), space(4), space(5) + insets.bottom),
            child: BaseButton(
              key: const ValueKey('asset-trade'),
              isBlock: true,
              onPressed: needsPremiumAccess
                  ? () => eventBus.publish(AppEvents.premiumPurchase, 'asset')
                  : () => showAddAssetTransaction(context, title: 'خرید و فروش دارایی', asset: asset),
              child: Text(
                needsPremiumAccess ? 'خرید و فروش - نیازمند اشتراک' : 'خرید و فروش ${asset['name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _unitOf(Rec asset) => jsTruthy(asset['unit']) ? '${asset['unit']}' : 'واحد';

  // like the loans summary: the total, then the unit price and its change
  Widget _summary(PoolatoColors p, Rec asset, Rec? rate) {
    final main = ref.watch(mainCurrencyProvider);
    final unitPrice = main.convertToMainCurrency(assetNumber(rate?['priceInIRT']), 'تومان');
    final count = assetNumber(asset['count']);
    // in USDT too, except for the dollar and tether themselves
    final usdtPrice = const ['USDT', 'USD'].contains(rate?['key']) ? 0 : assetNumber(rate?['priceInUSDT']);
    final color = p['on-primary-container'];
    final caption = PoolatoTypography.bodySmall.copyWith(color: color);
    final value = PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface);
    final currency = TextSpan(
      text: ' ${main.mainCurrency?['name'] ?? ''}',
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
    );

    Widget tile(String label, Widget child) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(2.5)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(label,
                    style: TextStyle(
                        fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                child,
              ],
            ),
          ),
        );

    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p['primary-container'], borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: space(1),
        children: [
          Text('ارزش دارایی شما', style: caption),
          Text.rich(
            TextSpan(children: [TextSpan(text: formatWholeAmount(count * unitPrice)), currency]),
            key: const ValueKey('asset-total'),
            style: TextStyle(
                fontFamily: kFontFamily, fontSize: 22, height: 32 / 22, fontWeight: FontWeight.w700, color: p.onSurface),
          ),
          Text('${formatAssetSize(count)} ${_unitOf(asset)}', key: const ValueKey('asset-count'), style: caption),
          SizedBox(height: space(1.5)),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: space(2),
              children: [
                tile(
                  'قیمت هر واحد',
                  Text.rich(TextSpan(children: [TextSpan(text: formatUnitPrice(unitPrice)), currency]), style: value),
                ),
                if (_isCustom)
                  tile('نوع', Text('دلخواه', style: value))
                else
                  tile('تغییر ۲۴ ساعته', ChangeBadge(changeValue: rate?['change24h'])),
              ],
            ),
          ),
          if (usdtPrice != 0)
            Text(
              '${formatUnitPrice(usdtPrice)} USDT',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 11, color: color),
            ),
        ],
      ),
    );
  }

  Widget _transaction(PoolatoColors p, Rec asset, Rec transaction) {
    final main = ref.watch(mainCurrencyProvider);
    final isBuy = transaction['type'] == 'buy';
    final unitPrice = main.convertToMainCurrency(assetNumber(transaction['priceAt']), 'تومان');
    final size = assetNumber(transaction['size']);
    // "۱ دی ۱۴۰۵ · خرید از صرافی"
    final meta = [
      formatJalaaliFullDate('${transaction['date']}', showDayName: false),
      if (jsTruthy(transaction['description'])) '${transaction['description']}',
    ].join(' · ');
    final icon = BaseIcon('arrow-down', size: 18, color: isBuy ? p['on-success-container'] : p.error);

    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey('asset-tx-${transaction['id']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => showEditAssetTransaction(context, asset: asset, transaction: {...transaction}),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3.5))),
          child: Row(
            spacing: space(3),
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: p[isBuy ? 'success-container' : 'error-container']),
                child: isBuy ? icon : RotatedBox(quarterTurns: 2, child: icon),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${isBuy ? 'خرید' : 'فروش'} ${formatAssetSize(size)} ${_unitOf(asset)}',
                      style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
                    ),
                    Text(
                      meta,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              // a very large amount shrinks instead of running out
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.45),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: formatWholeAmount(size * unitPrice)),
                          TextSpan(
                            text: ' ${main.mainCurrency?['name'] ?? ''}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                          ),
                        ]),
                        style: TextStyle(
                            fontFamily: kFontFamily, fontSize: 14, fontWeight: FontWeight.w700, color: p.onSurface),
                      ),
                      Text(
                        'هر واحد ${formatUnitPrice(unitPrice)}',
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 11, color: p.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
