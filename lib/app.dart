// Port of App.vue: theme, router, global listeners.
// Bootstrap work that belongs to later phases (notifications init, SMS reader,
// deep links, PREMIUM_PURCHASE paywall) is added in those phases.
import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:toastification/toastification.dart';

import 'components/general/initial_sync_overlay.dart';
import 'modules/event_bus/event_bus.dart';
import 'plugins/toast/toast.dart';
import 'router/config/route_names.dart';
import 'router/router.dart';
import 'stores/application/application_notifier.dart';
import 'stores/user/user_notifier.dart';
import 'stores/category/category_notifier.dart';
import 'stores/budgets/budget_notifier.dart';
import 'stores/goal/goal_notifier.dart';
import 'sync_service/budgets.dart';
import 'sync_service/categories.dart';
import 'sync_service/goals.dart';
import 'sync_service/resources.dart';
import 'sync_service/transactions.dart';
import 'stores/transaction/transaction_notifier.dart';
import 'composables/use_resource_form.dart' show ResourceFormHooks;
import 'utilities/error_reporter.dart';
import 'stores/resource/resource_notifier.dart';
import 'index_db/simple_stores.dart' show idbGetResources;
import 'index_db/transactions.dart';
import 'modules/balance_ledger/balance_ledger.dart' show isWalletResource, hasOpeningBalance;
import 'sync_service/sync_service.dart';
import 'theme/app_theme.dart';
import 'utilities/biometric_utilities.dart';

class PoolatoApp extends ConsumerStatefulWidget {
  const PoolatoApp({super.key, required this.container});
  final ProviderContainer container;

  @override
  ConsumerState<PoolatoApp> createState() => _PoolatoAppState();
}

class _PoolatoAppState extends ConsumerState<PoolatoApp> with WidgetsBindingObserver {
  late final GoRouter _router = createRouter(widget.container);

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // userStore.initTheme()
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(userProvider.notifier).applyTheme());
    _initDeepLinks();
    // sync-service/index.js group 1: userStore.updateProfile()
    SyncRegistry.group1['profile'] = () => widget.container.read(userProvider.notifier).updateProfile();
    SyncRegistry.group1['resources'] = () => resourcesInitialSync(widget.container);
    SyncRegistry.group1['categories'] = () => categoriesInitialSync(widget.container);
    SyncRegistry.reloads['resources'] = () => widget.container.read(resourceProvider.notifier).getResourceList();
    SyncRegistry.reloads['categories'] = () => widget.container.read(categoryProvider.notifier).getCategories();
    // group 3: budgetSync() (weight 5)
    SyncRegistry.group3['budgets'] = () => budgetsInitialSync(widget.container);
    SyncRegistry.reloads['budgets'] = () => widget.container.read(budgetProvider.notifier).getBudgets();
    SyncRegistry.group1['goals'] = () => goalsInitialSync(widget.container);
    SyncRegistry.group1['goalEntries'] = () => goalEntriesInitialSync(widget.container);
    SyncRegistry.reloads['goals'] = () => widget.container.read(goalProvider.notifier).loadGoals();
    SyncRegistry.reloads['goalEntries'] = () => widget.container.read(goalProvider.notifier).loadGoalEntries();
    // group 2: transactionSync() (weight 45)
    SyncRegistry.group2['transactions'] = () => transactionsInitialSync(widget.container);
    SyncRegistry.reloads['transactions'] =
        () => widget.container.read(transactionProvider.notifier).getTransactionList();
    _registerBalanceHooks();
    _registerTransactionHooks();
    // App.vue: eventBus.subscribeOn('PREMIUM_PURCHASE', messageTitle => open the paywall)
    _premiumSubscription = eventBus.subscribeOn(AppEvents.premiumPurchase, (messageTitle) {
      _router.pushNamed(
        RouteNames.premiumPurchase,
        queryParameters: {if (messageTitle is String) 'messageTitle': messageTitle},
      );
    });
  }

  EventSubscription? _premiumSubscription;

  /// What the transaction store does for earlier phases' stores and screens.
  void _registerTransactionHooks() {
    // transactionStore.addTransaction → budgetStore.checkForBudgetLimit
    TransactionNotifier.checkForBudgetLimit =
        (ref, transaction) => ref.read(budgetProvider.notifier).checkForBudgetLimit(transaction);
    // categoryStore.editCategory → transactionStore.updateTransactionsOnCategoryEdition
    CategoryNotifier.onCategoryEdited = (category) async =>
        widget.container.read(transactionProvider.notifier).updateTransactionsOnCategoryEdition(category);
    // useResourceForm: an edited wallet balance is saved as a مغایرت‌گیری transaction
    ResourceFormHooks.addBalanceAdjustment = (ref, {required resourceId, required balance}) async {
      await ref.read(transactionProvider.notifier).addBalanceAdjustment(resourceId: resourceId, balance: balance);
    };
  }

  /// sync-service/index.js rebuildBalances / prepareBalances, wallet half.
  /// Contacts (idbRepointContactReferences, idbRebuildContactBalances and the
  /// contact check of prepareBalances) join with contacts in Phase 10.
  void _registerBalanceHooks() {
    SyncRegistry.rebuildBalances = ({required bool allowMigration}) async {
      var wallets = 0;
      try {
        wallets = (await idbRebuildWalletBalances(allowMigration: allowMigration)).migrated;
        await widget.container.read(resourceProvider.notifier).getResourceList();
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': 'Failed to rebuild balances'});
      }
      return (wallets: wallets, contacts: 0);
    };
    SyncRegistry.needsBalanceMigration = () async {
      final resources = await idbGetResources();
      return resources.any((r) => isWalletResource(r) && !hasOpeningBalance(r));
    };
  }

  // App.vue: `poolato://slug` -> router.push('/slug') (launch URL and while running).
  void _initDeepLinks() {
    void handle(Uri uri) {
      if (uri.scheme != 'poolato') return;
      final slug = '${uri.host}${uri.path}';
      if (slug.isNotEmpty) _router.go('/$slug');
    }

    _appLinks.getInitialLink().then((uri) {
      if (uri != null) handle(uri);
    }).catchError((_) {});
    _linkSubscription = _appLinks.uriLinkStream.listen(handle, onError: (_) {});
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    _premiumSubscription?.unsubscribe();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  // matchMedia('(prefers-color-scheme: dark)') change listener
  @override
  void didChangePlatformBrightness() => ref.read(userProvider.notifier).applyTheme();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Passcode lock: lock again when the app goes to the background.
    // (not for the system biometric prompt, which some devices report as paused)
    if (state == AppLifecycleState.paused && !biometricPromptActive) {
      final passcode = ref.read(userProvider).passcode;
      if (passcode != null && passcode.isNotEmpty) {
        ref.read(applicationProvider.notifier).isAppUnlocked = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    Toast.isDark = user.isDarkTheme;
    return ToastificationWrapper(
      child: MaterialApp.router(
        title: 'Poolato',
        debugShowCheckedModeBanner: false,
        routerConfig: _router,
        // App.vue: <InitialSyncOverlay /> above everything
        builder: (context, child) => Stack(
          children: [
            child ?? const SizedBox.shrink(),
            Positioned.fill(child: InitialSyncOverlay(backButtonDispatcher: _router.backButtonDispatcher)),
          ],
        ),
        theme: buildPoolatoTheme(isDark: user.isDarkTheme, palette: user.palette),
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
  }
}
