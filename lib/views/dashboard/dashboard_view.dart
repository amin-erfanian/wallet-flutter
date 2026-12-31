// Port of views/dashboard/dashboard-view.vue (client 1.25.2).
// A primary header: the total of every wallet in the main currency (opens the
// wallets page; the info icon opens the breakdown when there are foreign
// currencies), the widgets-settings and account buttons, and the wallet
// carousel (tap: the wallet's transactions; کیف پول جدید: add a wallet).
// Below, overlapping the header by 36px: the premium banner and the active
// widgets in the user's order (or a hint to add some). A widget's dots open
// its actions: reorder (dashboard settings), remove, and for quick access its
// settings page.
// The notifications panel of the Vue page has no way to open it (its header
// button is gone), so it is not ported.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_header_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/glass_container.dart';
import '../../components/general/action_bottom_sheet.dart';
import '../../components/view_component/dashboard/banners/premium_finishing.dart';
import '../../components/view_component/dashboard/resource_carousel_component.dart';
import '../../composables/use_main_currency.dart';
import '../../router/config/route_names.dart';
import '../../stores/resource/resource_notifier.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../utilities/data_convertor_utilities.dart';
import '../add_resource/add_resource_view.dart';
import '../tools/resources/credit_wallet_detail.dart' show openCreditWalletDetail;
import '../tools/resources/currencies_breakdown.dart';
import '../tools/resources/resource_detail.dart' show openResourceDetail;
import 'dashboard_widgets.dart';

const List<String> _rialToman = ['ریال', 'تومان'];

const Map<String, String> _widgetSettingsRoutes = {
  'quick-access': RouteNames.quickAccessSettings,
};

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key});

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  // read once: dispose() must not use ref
  late final ResourceNotifier _resourceStore;

  @override
  void initState() {
    super.initState();
    _resourceStore = ref.read(resourceProvider.notifier);
  }

  @override
  void dispose() {
    // leaving by another route closes the wallet's page without clearing the
    // pick, and add transaction would keep preselecting it
    final store = _resourceStore;
    Future.microtask(() => store.selectResourceById(''));
    super.dispose();
  }

  List<Map<String, dynamic>> get _activeWidgets => [
        for (final w in ref.read(userProvider).data['widgets'] as List? ?? const [])
          Map<String, dynamic>.from(w as Map),
      ];

  void _setActiveWidgets(List<Map<String, dynamic>> widgets) =>
      ref.read(userProvider.notifier).patch({'widgets': widgets});

  // a wallet's own page, with its transactions
  void _showResourceTransactions(Map<String, dynamic> resource) => isCreditWallet(resource)
      ? openCreditWalletDetail(context, resource['id'])
      : openResourceDetail(context, resource['id']);

  void _goToSettings() => context.pushNamed(RouteNames.dashboardSettings);

  Future<void> _handleOpenActions(String widgetKey) async {
    final action = await showActionBottomSheet(
      context,
      title: 'ویرایش ویجت',
      items: dashboardWidgetActions(widgetKey),
    );
    if (action == null || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    switch (action) {
      case 'edit':
        _goToSettings();
      case 'delete':
        _setActiveWidgets([for (final w in _activeWidgets) if (w['key'] != widgetKey) w]);
      case 'setting':
        // each widget with settings has its own page under /widget-settings
        final routeName = _widgetSettingsRoutes[widgetKey];
        if (routeName != null) context.pushNamed(routeName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // credit wallets come last; they aren't part of the total balance
    final carouselResources = [...ref.watch(sortedResourcesProvider), ...ref.watch(creditWalletsProvider)];
    final totalBalance = ref.watch(totalBalanceProvider);
    final mainCurrency = ref.watch(mainCurrencyProvider);
    final activeWidgets = [
      for (final w in ref.watch(userProvider).data['widgets'] as List? ?? const []) Map<String, dynamic>.from(w as Map),
    ];

    num totalBalanceInMainCurrency = 0;
    for (final entry in totalBalance.entries) {
      totalBalanceInMainCurrency += mainCurrency.convertToMainCurrency(entry.value, entry.key);
    }
    final hasOtherThanMain = totalBalance.keys.any((c) => !_rialToman.contains(c));
    final mainCurrencyName = mainCurrency.mainCurrency?['name'];

    return ColoredBox(
      color: p.surface,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          child: Column(
            children: [
              // header
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 220),
                color: p.primary,
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space(5)),
                    child: Column(
                      children: [
                        Padding(
                          padding: EdgeInsets.only(bottom: space(5)),
                          child: Row(
                            children: [
                              // as far from its side as the buttons are from theirs
                              SizedBox(width: space(5)),
                              _booksPill(p, totalBalanceInMainCurrency, mainCurrencyName, hasOtherThanMain, totalBalance,
                                  mainCurrency),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: space(5)),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      BaseHeaderButton(
                                        key: const ValueKey('dashboard-widgets-settings'),
                                        icon: 'widgets.outline',
                                        label: 'تنظیمات ویجت‌ها',
                                        onPressed: _goToSettings,
                                      ),
                                      SizedBox(width: space(3)),
                                      BaseHeaderButton(
                                        key: const ValueKey('dashboard-account'),
                                        icon: 'user.outline',
                                        label: 'حساب کاربری',
                                        onPressed: () => context.pushNamed(RouteNames.account),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ResourceCarousel(
                          resourceList: carouselResources,
                          onCreateResource: () => showAddResourceFlow(context, ref),
                          onResourceTap: _showResourceTransactions,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // content, 36px over the header
              Transform.translate(
                offset: const Offset(0, -36),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kMaxWidth),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: space(5)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const PremiumFinishing(),
                          if (activeWidgets.isNotEmpty)
                            for (final widget in activeWidgets) ...[
                              SizedBox(height: space(2)),
                              KeyedSubtree(
                                key: ValueKey('dashboard-widget-${widget['key']}'),
                                child: dashboardWidgetBuilders['${widget['key']}']?.call(_handleOpenActions) ??
                                    const SizedBox.shrink(),
                              ),
                            ]
                          else
                            _noWidget(p),
                          // the end of the page (the 36px overlap is left below too)
                          SizedBox(height: math.max(0, MediaQuery.paddingOf(context).bottom - 36)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // same height and surface as the round header buttons
  Widget _booksPill(
    PoolatoColors p,
    num total,
    Object? mainCurrencyName,
    bool hasOtherThanMain,
    Map<Object?, num> totalBalance,
    MainCurrency mainCurrency,
  ) {
    return GestureDetector(
      key: const ValueKey('dashboard-books'),
      onTap: () => context.pushNamed(RouteNames.resources),
      child: GlassContainer(
        height: 40,
        padding: EdgeInsetsDirectional.only(start: space(3), end: space(4)),
        shadow: kHeaderGlassShadow,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BaseIcon('books', size: 26, color: p.onSurface),
            SizedBox(width: space(2)),
            Text(
              '${formatNumberWithCommas(total)} ${mainCurrencyName ?? ''}',
              key: const ValueKey('dashboard-total'),
              style: TextStyle(fontFamily: kFontFamily, fontSize: 16, fontWeight: FontWeight.w500, color: p.onSurface),
            ),
            if (hasOtherThanMain) ...[
              SizedBox(width: space(2)),
              GestureDetector(
                key: const ValueKey('dashboard-breakdown'),
                onTap: () => showCurrenciesBreakdown(
                  context,
                  currencyBreakdownList: currencyBreakdownListOf(totalBalance, mainCurrency),
                  mainCurrencyName: mainCurrencyName == null ? null : '$mainCurrencyName',
                ),
                child: BaseIcon('info', size: 20, color: p.onSurface),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _noWidget(PoolatoColors p) {
    final style = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20);
    return Container(
      margin: EdgeInsets.only(top: space(10)),
      padding: EdgeInsets.all(space(5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('هیچ ویجتی رو به صفحه داشبورد اضافه نکردید.', style: style),
          SizedBox(height: space(2)),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'برای اضافه کردن ویجت روی دکمه تنظیمات در بالای صفحه کلیک کنید تا به صفحه '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  key: const ValueKey('dashboard-no-widget-link'),
                  onTap: _goToSettings,
                  child: Text(
                    'ویجت‌ها',
                    style: style.copyWith(fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
                  ),
                ),
              ),
              const TextSpan(text: ' منتقل بشید.'),
            ]),
            textAlign: TextAlign.justify,
            style: style,
          ),
        ],
      ),
    );
  }
}
