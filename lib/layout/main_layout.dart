// Port of layout/main.layout.vue (shell for routes with meta.layout = 'main').
// Setup: reloadAppData, prepareBalances → auto sync (also on resume), premium
// token, gift / update modals, filter sync, pull-to-refresh.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../components/general/exit_app_bottom_sheet.dart';
import '../components/general/pull_to_refresh.dart';
import '../components/general/update_modal.dart';
import '../components/single_instance/the_footer.dart';
import '../modules/storage_manager/local_storage.dart';
import '../router/config/route_names.dart';
import '../services/payment_service.dart' as payment_service;
import '../stores/application/application_notifier.dart';
import '../stores/assets/assets_notifier.dart';
import '../stores/category/category_notifier.dart';
import '../stores/filter/filter_notifier.dart';
import '../stores/resource/resource_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../sync_service/sync_service.dart';
import '../theme/poolato_colors.dart';
import '../theme/typography.dart';
import '../utilities/is_premium_user_utilities.dart';

/// The pages whose route has no `meta.color` in routes.js.
const Set<String> _primaryTopPages = {
  RouteNames.dashboard,
  RouteNames.transactions,
  RouteNames.due,
  RouteNames.loanDetail,
  RouteNames.checkDetail,
  RouteNames.goalDetails,
};

class MainLayout extends ConsumerStatefulWidget {
  const MainLayout({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // main.layout.vue setup: reloadAppData() (every registered store loads
    // its data from IndexedDB). A microtask, as stores that update their
    // state synchronously (transactionStore's isLoading) can't do it while
    // the tree is building.
    Future.microtask(reloadAppData);
    // main.layout.vue setup: the rates of the assets and of the currencies,
    // the stored ones when offline
    Future.microtask(() {
      if (!mounted) return;
      ref.read(assetsProvider.notifier).getAssetsValue(showErrorNotification: false);
      ref.read(applicationProvider.notifier).getUpdatedCurrencies(showErrorNotification: false);
    });
    // main.layout.vue watchers (immediate): new wallets and categories get
    // checked in the transactions filter
    ref.listenManual(resourceProvider.select((s) => s.allResources), (_, resources) {
      // not during build: the filter store would change while widgets build
      Future.microtask(() {
        if (mounted) ref.read(filterProvider.notifier).syncWithResources(resources);
      });
    }, fireImmediately: true);
    ref.listenManual(categoryProvider.select((s) => s.categories), (_, categories) {
      Future.microtask(() {
        if (mounted) ref.read(filterProvider.notifier).syncWithCategories(categories);
      });
    }, fireImmediately: true);
    // Sync automatically when the app opens, once the balances are derived
    // from the local transactions (this also migrates older data)
    prepareBalances().whenComplete(_autoSync);
    // Sync again whenever the app returns to the foreground.
    _lifecycle = AppLifecycleListener(onResume: _autoSync);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bootstrap();
      // <UpdateModal /> onMounted (runs alongside the layout setup)
      if (mounted) checkForUpdates(context, ref);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Auto-sync the app's data silently. Only runs when sync is activated,
  /// auto-sync is enabled, the user is logged in and is a premium user.
  Future<void> _autoSync() async {
    if (!mounted) return;
    final user = ref.read(userProvider);
    if (user.data['syncActivation'] != true ||
        user.data['autoSyncEnabled'] != true ||
        !user.isLoggedIn) {
      return;
    }
    if (!await isPremiumUser()) return;
    try {
      await initialSync();
      reloadAppData();
    } catch (error) {
      debugPrint('[MainLayout] Auto sync failed: $error');
    }
  }

  /// refreshData: a sync asked for by pulling the page down
  Future<void> _refreshData() async {
    await initialSync();
    reloadAppData().ignore();
  }

  /// App.vue's pageTopColor: `route.meta.color || '--palette-primary'` (the
  /// tools page overrides its own with the surface).
  Color _pageTopColor(PoolatoColors palette) =>
      _primaryTopPages.contains(GoRouterState.of(context).topRoute?.name) ? palette.primary : palette.surface;

  /// main.layout.vue setup: premium token refresh + gift / signup gift sheets.
  Future<void> _bootstrap() async {
    final user = ref.read(userProvider);
    final notifier = ref.read(userProvider.notifier);

    if (user.data['showSignupGiftModal'] == true) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      await context.pushNamed(RouteNames.signupPremium);
      notifier.patch({'showSignupGiftModal': false});
    }

    if (!user.isLoggedIn) return;
    try {
      final tokenData = await payment_service.getPremiumToken();
      if (tokenData is! Map) return;
      final premiumToken = tokenData['premiumToken'];
      final gift = tokenData['gift'];
      if (premiumToken != null) {
        localStorage.setItem('premium-token', premiumToken);
        notifier.patch({'hasCompletedAssetSelection': false});
      } else {
        localStorage.setItem('premium-token', null);
      }
      if (gift is String && gift.isNotEmpty && ref.read(userProvider).data['seenGiftModal'] != true && mounted) {
        await context.pushNamed(RouteNames.premiumGift, queryParameters: {'gift': gift});
        notifier.patch({'seenGiftModal': true});
      }
    } catch (_) {
      // offline: keep the stored token
    }
  }

  /// useBackButton.composable.js: overlays are routes (popped by the Navigator
  /// first); on the dashboard, back opens the exit sheet (a second back there
  /// exits, see exit_app_bottom_sheet.dart); elsewhere go back, or to the
  /// dashboard when there is nothing to go back to.
  void _onBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    if (router.routerDelegate.currentConfiguration.uri.path != '/') {
      router.go('/');
      return;
    }
    showExitAppBottomSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: _body(palette),
    );
  }

  Widget _body(PoolatoColors palette) {
    final child = widget.child;
    return ColoredBox(
      color: palette.disabled,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: PullToRefresh(
            enabled: ref.watch(userProvider.select((user) => user.data['pullToRefreshEnabled'] == true)),
            color: _pageTopColor(palette),
            onRefresh: _refreshData,
            child: ColoredBox(
              color: palette.surface,
              child: Column(
                children: [
                  Expanded(child: child),
                  const TheFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
