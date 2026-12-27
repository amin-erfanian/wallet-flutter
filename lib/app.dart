// Port of App.vue: theme, router, global listeners.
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
import 'sync_service/assets.dart';
import 'sync_service/budgets.dart';
import 'sync_service/categories.dart';
import 'sync_service/goals.dart';
import 'sync_service/loans.dart';
import 'sync_service/contacts.dart';
import 'sync_service/notes.dart';
import 'stores/contacts/contacts_notifier.dart';
import 'stores/debt/debt_notifier.dart';
import 'stores/draft_transactions/draft_transactions_notifier.dart';
import 'index_db/checks.dart' show idbGetPopulatedChecks;
import 'stores/assets/assets_notifier.dart';
import 'stores/check/check_notifier.dart';
import 'stores/note/note_notifier.dart';
import 'index_db/contacts.dart' show idbRepointContactReferences;
import 'components/shared/resource_bottom_sheet_component.dart' show ResourceSheetHooks;
import 'components/view_component/tools/contacts/add_contact.dart' show showAddContact;
import 'modules/contact_redirects/contact_redirects.dart' show isReplacedContact;
import 'services/notification_service.dart';
import 'services/reminder_scheduler.dart';
import 'services/sms_reader_service.dart';
import 'components/shared/sms_conversations_bottom_sheet_component.dart' show showSmsConversations;
import 'utilities/is_premium_user_utilities.dart';
import 'utilities/js_values.dart' show jsTruthy;
import 'views/add_resource/add_bank_resource.dart' show BankSmsHooks;
import 'stores/loan/loan_notifier.dart';
import 'stores/notifications/notifications_notifier.dart';
import 'stores/reminder/reminder_notifier.dart';
import 'views/tools/settings/settings.dart' show SettingsHooks;
import 'sync_service/resources.dart';
import 'sync_service/transactions.dart';
import 'stores/transaction/transaction_notifier.dart';
import 'composables/use_resource_form.dart' show ResourceFormHooks;
import 'utilities/error_reporter.dart';
import 'stores/resource/resource_notifier.dart';
import 'index_db/simple_stores.dart' show idbGetContacts, idbGetResources, idbSetLatestProcessedTimestamp;
import 'index_db/transactions.dart';
import 'modules/balance_ledger/balance_ledger.dart' show isWalletResource, hasOpeningBalance, hasContactOpeningBalance;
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
    // group 1: loanSync(), reminderSync() (Phase 9)
    SyncRegistry.group1['loans'] = () => loansInitialSync(widget.container);
    SyncRegistry.group1['reminders'] = () => remindersInitialSync(widget.container);
    SyncRegistry.reloads['loans'] = () => widget.container.read(loanProvider.notifier).getLoans();
    SyncRegistry.reloads['reminders'] = () => widget.container.read(reminderProvider.notifier).loadReminders();
    // group 1: contactsSync(); group 2: debtsSync() (weight 3) (Phase 10)
    SyncRegistry.group1['contacts'] = () => contactsInitialSync(widget.container);
    SyncRegistry.group2['debts'] = () => debtsInitialSync(widget.container);
    SyncRegistry.reloads['contacts'] = () => widget.container.read(contactsProvider.notifier).getContacts();
    SyncRegistry.reloads['debts'] = () => widget.container.read(debtProvider.notifier).getDebts();
    // group 1: noteSync(); group 2: checkSync() (weight 3) (Phase 11)
    SyncRegistry.group1['notes'] = () => notesInitialSync(widget.container);
    SyncRegistry.group2['checks'] = () => checksInitialSync(widget.container);
    SyncRegistry.reloads['notes'] = () => widget.container.read(noteProvider.notifier).loadNotes();
    SyncRegistry.reloads['checks'] = () => widget.container.read(checkProvider.notifier).loadChecks();
    // group 1: assetSync(), customAssetValueSync(); group 2:
    // assetTransactionSync() (weight 4) (Phase 12)
    SyncRegistry.group1['assets'] = () => assetsInitialSync(widget.container);
    SyncRegistry.group1['customAssetValues'] = () => customAssetsValueInitialSync(widget.container);
    SyncRegistry.group2['assetTransactions'] = () => assetTransactionsInitialSync(widget.container);
    SyncRegistry.reloads['assets'] = () => widget.container.read(assetsProvider.notifier).getAssets();
    // (Phase 13) drafts live on this device only: nothing to sync
    SyncRegistry.reloads['draftTransactions'] =
        () => widget.container.read(draftTransactionsProvider.notifier).loadDraftTransactions();
    _registerSmsHooks();
    _registerBalanceHooks();
    _registerTransactionHooks();
    _registerReminderHooks();
    _registerContactHooks();
    // App.vue: eventBus.subscribeOn('PREMIUM_PURCHASE', messageTitle => open the paywall)
    _premiumSubscription = eventBus.subscribeOn(AppEvents.premiumPurchase, (messageTitle) {
      _router.pushNamed(
        RouteNames.premiumPurchase,
        queryParameters: {if (messageTitle is String) 'messageTitle': messageTitle},
      );
    });
  }

  EventSubscription? _premiumSubscription;
  EventSubscription? _smsSubscription;

  DraftTransactionsNotifier get _drafts => widget.container.read(draftTransactionsProvider.notifier);

  /// Phase 13: bank SMS. The wallets' numbers go to the native reader, a
  /// message from one of them becomes a draft transaction.
  void _registerSmsHooks() {
    ResourceNotifier.onResourcesChanged = smsReaderService.updateTrackedNumbersFromResources;
    ResourceNotifier.onWalletDeleted = () => _drafts.reconcileDraftResources();
    if (smsReaderService.isNative) {
      BankSmsHooks.ensurePermissions = smsReaderService.ensurePermissions;
      BankSmsHooks.pickConversation = showSmsConversations;
      BankSmsHooks.normalizePhoneNumber = normalizePhoneNumber;
      BankSmsHooks.setLatestProcessedTimestamp = idbSetLatestProcessedTimestamp;
    }
    _smsSubscription = eventBus.subscribeOn(knownSmsReceivedEvent, (payload) async {
      try {
        if (!await isPremiumUser()) return;
        await _drafts.addDraftTransactionFromSms(Map<String, dynamic>.from(payload as Map? ?? const {}));
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': '[App] Failed to append draft transaction'});
      }
    });
  }

  /// App.vue onMounted, after the notifications.
  Future<void> _initializeSmsReader() async {
    if (!smsReaderService.isNative) return;
    try {
      await smsReaderService.init(autoRequest: false);
      await widget.container.read(resourceProvider.notifier).getAllResources();
      // In Vue the paywall isn't listening yet at this point, so a user
      // without Plus sees nothing; here it is, so don't ask for it.
      if (await isPremiumUser()) await _drafts.syncMissedSms();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[App] Failed to initialize SMS reader'});
    }
  }

  /// What the background receiver queued while the app was away.
  Future<void> _ingestQueuedSmsFromNative() async {
    if (!await isPremiumUser()) return;
    for (final message in await smsReaderService.drainQueuedMessages()) {
      try {
        await _drafts.addDraftTransactionFromSms({
          'address': jsTruthy(message['normalizedAddress']) ? message['normalizedAddress'] : message['address'],
          'body': message['body'] ?? '',
          'timestamp': message['timestamp'],
        });
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': '[App] Failed to ingest queued sms'});
      }
    }
  }

  /// Phase 10: what earlier phases' screens and stores need of the contacts.
  void _registerContactHooks() {
    // the resource sheet's contact tab and the add-contact button
    ResourceSheetHooks.sortedContacts = sortedContactsProvider;
    ResourceSheetHooks.openAddContact = (context) => showAddContact(context);
    // a transfer with a contact moves its balance
    TransactionNotifier.refreshContacts = (ref) => ref.read(contactsProvider.notifier).getContacts();
    // contactsStore.reloadContactReferences: the stores showing what moved
    ContactsNotifier.reloadReferencingStores = () async {
      await Future.wait([
        widget.container.read(debtProvider.notifier).getDebts(),
        widget.container.read(transactionProvider.notifier).getTransactionList(),
        widget.container.read(checkProvider.notifier).loadChecks(),
      ]);
    };
  }

  /// Phase 9: notifications and reminders (App.vue's
  /// notificationsStore.initialize() + reminderStore.initialize(), and
  /// onAppResume on coming back), the daily reminder of the settings and the
  /// budget warnings.
  void _registerReminderHooks() {
    ReminderSchedulerHooks.container = widget.container;
    ReminderSchedulerHooks.getChecks = idbGetPopulatedChecks;
    ReminderSchedulerHooks.reloadReminders = () => widget.container.read(reminderProvider.notifier).loadReminders();
    // a tapped notification opens its item's page
    NotificationService.onRoute = (route) => _router.push(route);
    BudgetNotifier.createNotification = (ref, {required title, required body}) {
      notificationsStore.createNotification(title: title, body: body).catchError((_) {});
    };
    SettingsHooks.toggleReminder = (type, enabled) async {
      if (type != 'daily') return enabled;
      try {
        if (enabled) {
          final granted = await notificationsStore.requestNotificationPermissions();
          if (!granted) return false;
          final reminders = widget.container.read(userProvider).data['reminders'];
          final time = reminders is Map && reminders['daily'] is Map ? (reminders['daily'] as Map)['time'] : null;
          int read(String key) => time is Map && time[key] is num ? (time[key] as num).toInt() : 0;
          await notificationsStore.scheduleDailyTransactionReminder(read('hour'), read('minute'));
          return true;
        }
        await notificationsStore.cancelNotification(dailyTransactionReminderId);
        return false;
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': 'Failed to toggle daily notification'});
        return false;
      }
    };
    SettingsHooks.rescheduleDaily = (hour, minute) => notificationsStore.scheduleDailyTransactionReminder(hour, minute);

    Future.microtask(() async {
      try {
        await notificationsStore.initialize();
        await widget.container.read(reminderProvider.notifier).initialize();
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': '[App] Failed to initialize notifications'});
      }
      if (mounted) await _initializeSmsReader();
    });
  }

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
      // What still references a replaced contact (also records just pulled,
      // made on a device that didn't know yet) moves to the contact that
      // replaced it first, so its balance is derived with them. The next
      // sync pushes them.
      try {
        await idbRepointContactReferences();
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': 'Failed to move references to replaced contacts'});
      }
      var wallets = 0;
      try {
        wallets = (await idbRebuildWalletBalances(allowMigration: allowMigration)).migrated;
        await widget.container.read(resourceProvider.notifier).getResourceList();
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': 'Failed to rebuild balances'});
      }
      var contacts = 0;
      try {
        contacts = (await idbRebuildContactBalances(allowMigration: allowMigration)).migrated;
        await widget.container.read(contactsProvider.notifier).getContacts();
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': 'Failed to rebuild contact balances'});
      }
      return (wallets: wallets, contacts: contacts);
    };
    SyncRegistry.needsBalanceMigration = () async {
      final (resources, contacts) = await (idbGetResources(), idbGetContacts()).wait;
      return resources.any((r) => isWalletResource(r) && !hasOpeningBalance(r)) ||
          contacts.any((c) => !isReplacedContact(c) && !hasContactOpeningBalance(c));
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
    _smsSubscription?.unsubscribe();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  // matchMedia('(prefers-color-scheme: dark)') change listener
  @override
  void didChangePlatformBrightness() => ref.read(userProvider.notifier).applyTheme();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // the permission may have changed, and the window moved ahead
    if (state == AppLifecycleState.resumed) {
      _ingestQueuedSmsFromNative().ignore();
      widget.container.read(reminderProvider.notifier).onAppResume().catchError((_) {});
    }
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
