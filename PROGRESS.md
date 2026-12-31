# Migration progress log

Read `MIGRATION_PLAN.md` first. Then continue from the first unchecked item below.
Rules: never modify `c:\poolato\client`. Build an APK at the end of every phase. Update this file after every step.

## How to build / test (Windows, mirrors)
```powershell
$env:PUB_HOSTED_URL='https://pub.flutter-io.cn'; $env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'
cd C:\poolato\flutter
C:\flutter\bin\flutter.bat analyze --no-pub
C:\flutter\bin\flutter.bat test --no-pub
C:\flutter\bin\flutter.bat build apk --debug --dart-define-from-file=env/zarinpal.env
```
- The first Gradle build takes ~12 min (it downloads Gradle 9.3.1, AGP 9.1, Kotlin 2.4). Later builds are faster.
- `env/*.env` are gitignored (they hold BACKUP_SECRET = the Vue app's cipher key). `env/.env.example` documents the keys.

## Tools I wrote (in the session scratchpad; recreate them if they are gone)
- `extract-icons.js`: copies the `<template>` SVG of every `components/common/icons/**/*.icon.vue` into `assets/icons/**.svg` (298 icons; `currentColor` is kept and resolved by `SvgTheme`).
- `js2dart.mjs <src.js> <out.dart>`: evaluates a data-only JS module and writes Dart `const` literals (used for `lib/constants/*`).

## Machine changes made
- Installed **Android SDK Platform 37.0** (`C:\Android\Sdk\platforms\android-37.0`) from the gvt1 redirector, sha1 `ed8ebf7f8822a4de5686d427f237d2fa30ff7410` verified, `package.xml` written. flutter_local_notifications 23 and permission_handler_android 14 have `compileSdk = 37`; without it Gradle silently hangs trying dl.google.com. App `compileSdk = 37`, core library desugaring enabled (desugar_jdk_libs 2.1.5).

## Phase 0: spikes
- [x] Project created: `flutter create --project-name poolato --org ir.poolato_co.app --platforms android client-flutter`
- [x] applicationId / namespace = `ir.poolato_co.app.twa` (same as the Capacitor app → installs as an update); MainActivity moved to `kotlin/ir/poolato_co/app/twa/`
- [x] version `1.22.1+59` (Capacitor app is versionCode 58)
- [x] All dependencies resolved through the pub mirror (see pubspec.yaml)
- [x] `flutter_inappwebview` REMOVED: its android module (1.1.3) uses `proguard-android.txt`, which AGP 9 rejects. The legacy IndexedDB reader will be native Kotlin (android.webkit.WebView + shouldInterceptRequest on https://localhost) behind a MethodChannel.
- [x] Debug APK builds with every native plugin (2026-11-11, build/app/outputs/flutter-apk/app-debug.apk, ~180 MB debug). First full Gradle run ~20 min; rebuilds ~2-3 min.
- [ ] Spike: read legacy walletDB from the Capacitor WebView data on a real device (install 1.22.1 APK, add data, install this APK over it)
- [x] Spike: headless Dart SMS extraction from the BroadcastReceiver (written in Phase 13, `SmsExtractor.kt`; device test pending)

## Phase 1: skeleton
- [x] `lib/theme/`: palette_tokens.dart (every `--palette-*` token light/dark + 6 seasonal palettes + icon colors + toast colors), poolato_colors.dart (ThemeExtension, `context.palette`), typography.dart (all `typography()` levels, radii, space(), max width 480), app_theme.dart
- [x] Fonts IranYekan 400/700/900, images, xlsx template copied into `assets/`; pubspec registers them
- [x] `assets/icons/**` (298 SVGs) + `components/common/base/base_icon.dart`
- [x] `lib/config/env.dart` (APP_MODE, APP_PROVIDER, BACKUP_SECRET, baseUrl mapper); env files for zarinpal / bazaar(bazaarpay) / myket / dev
- [x] `lib/constants/*` generated from the JS constants (banks, currencies, default categories, icons, palette colors, premium features, tools tiles, widgets, check statuses, events, jalaali month names, assess, stepper)
- [x] `lib/modules/event_bus/event_bus.dart` (same API: subscribeOn / publish / unsubscribe; `AppEvents.premiumPurchase`)
- [x] `lib/utilities/data_convertor_utilities.dart`, `persian_to_english_digits_utilities.dart` (+ tests)
- [x] `lib/libs/cipher.dart`: CryptoJS-compatible AES (tested against a real crypto-js vector)
- [x] `lib/index_db/index_db.dart`: drift DB `walletDB`, 16 tables from TableSpecs, lossless Map codec with `extras`, generic get/getAll/put/delete/clear, default + permanent categories seeding (+ tests, in-memory SQLite works in `flutter test`)
- [x] `lib/router/transitions.dart` (FadeTransitionPage 0.2s, SlidePage 0.4/0.3s, SlideUpPage 0.3s, BottomSheetPage) + `components/common/base/base_bottom_sheet.dart` (PoolatoSheetRoute, sizes, handle, header, drag thresholds, `showPoolatoSheet`)
- [x] `index_db/database_provider.dart` (`dbPromise` global + `databaseProvider`; `setDatabaseForTesting`)
- [x] `index_db/simple_stores.dart`: same-name helpers for resources, categories, contacts, debts, loans, notes, currency, assets-value, custom-assets-value, draft-transactions, processed-sms. TODO when each feature is ported: split into one file per IDB file and add the "populated"/special helpers (transactions.js incl. idbStoreTransactionWithResourceDelta, assets.js, budgets.js, checks.js, asset-transactions.js)
- [x] `modules/storage_manager/local_storage.dart` (sync getItem/setItem/removeItem; token + premium-token in secure storage)
- [x] `libs/http.dart` (dio; same headers/unwrap/401/toasts; throws HttpError)
- [x] `utilities/error_reporter.dart` (+ `config/app_info.dart` version from FLUTTER_BUILD_NAME)
- [x] `plugins/toast/toast.dart` (toastification, same config)
- [x] `services/user_service.dart`, `services/application_service.dart`
- [x] `stores/user/` (state persisted as the same `user` JSON blob, all actions, theme apply, passcode) and `stores/application/` (isAppUnlocked, currencies, hasUpdate)
- [x] router: `router/config/route_names.dart`, `routes.dart` (all real routes, titles, auth/main ShellRoutes, `viewBuilders` / `sheetBuilders` registries so each phase plugs its screens in), `guards.dart` (intro, auth, **passcode lock ON**), `router.dart` (refresh on user/lock changes, 401 → /login)
- [x] layouts: `layout/main_layout.dart` (footer + back button: double-back exit on dashboard), `layout/auth_layout.dart`; `components/single_instance/floating_footer.dart` (was `the_footer.dart` before client 2.1)
- [x] `main.dart`, `app.dart` (fa-IR RTL, theme from user store, system brightness, re-lock on background)
- [x] `views/coming_soon_view.dart` (placeholder for not-yet-ported routes), `views/not_found_view.dart`
- [x] base kit so far: base_icon, base_bottom_sheet, base_modal (`showBaseModal`), base_button, base_return_header, base_toggle, base_skeleton, base_choice (checkbox, radio), base_expansion, base_sheet_header
- [x] tests: 83 passing after session 4 (57 after the client sync; 42 after session 3; 33 after session 2; session 1: 15 = cipher, converters, DB, intro flow, lock, main shell, paywall, set passcode; session 2 added jalaali/period utilities, pickers, update modal, profile flow, category store; session 3: sync diff, relative dates, OTP resend, passcode verify, initial sync overlay)
- Gradle: `android/build.gradle.kts` allprojects repositories now include the gvt1 redirector first (project-level repos override the init.d settings repos; without it `androidx.core:1.18.0` was not found)
- [x] (session 2) `libs/jalaali.dart`: 1:1 port of the jalaali-js algorithms (toJalaali/toGregorian/isLeap/monthLength, **no validation**, rolls over like JS), `jsDay()` (= JS getDay), `splitJalaali()` (= `split('/').map(Number)`). Not shamsi_date: that one throws on e.g. 1403/12/30 in a non-leap year.
- [x] (session 2) utilities: `jalaali_calculations.dart`, `get_formatted_date.dart`, `period_context_manager.dart` (contexts/ranges stay JSON Maps; lastSalary `from` can be `false`), `get_period_type_filter_range.dart` (takes lastSalaryDate/firstTransactionDate as params until the transaction store exists), `compare_jalaali_date_utilities.dart`, `remove_date_padding_utilities.dart`. Functions that read "now" take an optional `now:` for tests. Test vectors in `test/utilities/jalaali_test.dart` were produced by the real jalaali-js + the Vue utility files under node.
- [x] (session 2) `components/general/date_picker.dart` (`DatePicker` + shared `JalaaliMonthPicker`), `calendar.dart` (same grid, flags: no today button, arrows hidden in year/month view, row gap, due bullets), `components/common/custom_picker.dart` (snapping wheel, emits when scrolling settles), `time_picker.dart` (`TimeOfDayValue` record), `components/common/base/base_select.dart` (OverlayPortal dropdown + click-outside)
- [x] (session 4) base-text-input-new, base-tab-switcher, options (popup route), loading-circle-tick, BaseButton `loading` slot, BaseTextInput `textStyle`
- [ ] base kit remaining: base-number-input, base-number-decimal, base-text-area, base-tab, base-slider, base-carousel, base-tooltip, base-chart (fl_chart), other loading spinners
- [x] Phase 1 APK build

## Phase 2: intro + user store + settings/palette/theme
- [x] `views/intro/intro_view.dart` (header, skip, stepper, fade out-in steps; steps are in-view state, not routes: they were a `<component :is>` stepper, not custom pages), `greetings.dart`, `theme.dart`
- [x] (session 4) `main_currency.dart` (currencies sheet, main only) and `resource.dart` (add-wallet flow, then the first wallet as a `ResourceCard`; شروع disabled until a wallet exists). `IntroStepScaffold.headingAlign` added (the resource heading is justified).
- [~] `reminder.dart`: placeholder (heading + next/back) until Phase 9
- [x] `views/tools/palette/palette.dart` (display mode radios + 6 palettes grid)
- [x] `views/tools/settings/settings.dart` (all sections). Main-currency sheet wired in session 4. Hooks to connect later via `SettingsHooks`: default wallet/category pickers (**Phase 5**: they are the add-transaction `resource-selection` / `category-selection` components), reminders + time pickers (Phase 9)
- [x] Phase 2 APK build (same build)

## Phase 3: auth + profile + premium + passcode
- [x] `plugins/vee_validate/rules.dart` (custom + used built-in rules, fa messages, `validate(value, 'required|phoneNumber', label)`)
- [x] `components/common/base/base_text_input.dart` (BaseTextInput + BasePasswordInput), `components/general/otp.dart`
- [x] `sync_service/sync_service.dart` (initialSync/reloadAppData orchestrator; entity syncs register in `SyncRegistry` per phase)
- [x] views: login, signup, signup confirm (OTP), forget password, reset password, change password (+ `views/auth/auth_widgets.dart`)
- [x] lock: `views/lock_view.dart` (SHA-256 passcode, shake error, redirectPath) + `components/single_instance/numpad_keyboard.dart`; guard ON; re-lock on background (app.dart)
- [x] `views/tools/tools_view.dart` (profile header, account type/expiry, tiles; `?currentPage=profile` opens the profile route) + `components/general/profile_avatar.dart` (+ `assets/images/avatar/{male,female}.svg` extracted, shirt = currentColor = primary)
- [x] route `profile` (/tools/profile) registered as a custom page with SlideUpPage; the screen itself is still the placeholder
- [x] (session 6, client 1.25) **the profile panel is gone upstream**: replaced by `views/tools/account/` (account, edit-profile, change-password; routes `/tools/account`, `/tools/account/edit`, `/tools/account/password`), delete-data moved to settings (`components/view_component/tools/profile/delete_data.dart`), `profile.dart`, `profile_avatar.dart` (no users upstream) and `views/auth/change_password_view.dart` deleted. The lines below describe the old version.
- [x] (session 2) profile: `components/view_component/tools/profile/profile.dart` registered as `viewBuilders[RouteNames.profile]`; `reset_data_otp.dart` = sheet route `reset-data-otp` (`?title=`; the sheet itself runs `confirmDeleteUserServerData` because a route cannot hand `isLoading` back to its opener). Logout = DB wipe + `localStorage.clear()` (new) + `reloadApp()` → guards send the user to the intro, like the Vue reload. "همگام سازی و خروج" runs `initialSync()` first.
- [x] (session 2) `utilities/reload_app.dart`: replacement for `window.location.reload()` (invalidate user/application providers, `reloadAppData()`, `router.go`)
- [x] (session 2) `SyncRegistry` groups are now keyed Maps (`SyncRegistry.group1['profile'] = ...`), so re-registering replaces instead of duplicating. `app.dart` registers group 1 `profile` → `userStore.updateProfile()` (was missing).
- [x] (session 2) `showConfirmationModal`: if `onConfirm` throws, the modal stays open (the Vue parent only closed it on success)
- [ ] status-bar colour per page (`usePageTopColor`, e.g. primary on the profile page) is not ported anywhere yet; do it with `AnnotatedRegion<SystemUiOverlayStyle>` when convenient
- [ ] logout / delete-data flows are not covered by tests (need a logged-in fixture: mock secure-storage `read('token')` + a JWT). Check them on a device.
- [x] `utilities/is_premium_user_utilities.dart` (RS256 verify sub/aud/uid, remaining days)
- [x] `services/payment_service.dart` (provider from env), `views/tools/premium/premium.dart` + `premium_content.dart` (plans, discount, monthly price, features, buy → external browser; guest → login), `constants/premium_messages.dart` (generated)
- [x] paywall = sheet route `premium-purchase` (full, title پولاتو پلاس, `?messageTitle=`); App subscribes to `PREMIUM_PURCHASE` and pushes it (tested)
- [x] `views/payment/payment_result_view.dart` (success refreshes premium token / failed)
- [x] deep links `poolato://<route>` via app_links (launch + running) in app.dart
- [x] main layout bootstrap: premium token refresh (logged in), `premium-gift` sheet once (`seenGiftModal`), `signup-premium` sheet 1s after signup (`showSignupGiftModal`) (`components/general/premium_gift_modal.dart`)
- [x] (session 2) main layout: update modal (`components/general/update_modal.dart`, `checkForUpdates` runs on layout mount; native rules: critical = persistent + disabled button, else "متوجه شدم" stores `dismissed-version`)
- [x] (session 3) main layout: auto sync on open/resume (+ prepareBalances first)
- [x] main layout: filter sync with resources/categories (Phase 7), pull-to-refresh (Phase 14)
- [x] passcode settings page `/tools/passcode` + sheet route `set-passcode` (choose/confirm slides) (tested end to end)
- [x] Phase 3 APK build (2026-11-16, session 2: profile + update modal in; `app-debug.apk` built in 214 s)

## Android project
- applicationId/namespace `ir.poolato_co.app.twa`, launchMode singleTask, `poolato://` deep link filter, INTERNET permission, https VIEW query (url_launcher)
- Launcher icons + splash (white + 200dp splash_logo) + `ic_stat_notification` copied from the Capacitor project
- `flutter_native_splash` REMOVED (its Android module needs platform 31; the splash is set by hand in launch_background.xml instead)

## Phase 4: wallets + categories + currency selection (DONE, session 4; started in session 2)
- [x] `libs/object_id.dart`: `ObjectId().toHexString()` (bson-objectid replacement: 4-byte seconds + 5 random + 3-byte counter)
- [x] `utilities/js_array.dart`: `jsSorted` (stable, like JS sort; Dart's sort is not) + `compareByIndex` (missing index = "equal", like NaN in V8)
- [x] `modules/event_bus/event_bus.dart`: `PremiumPurchaseError` (what stores throw after publishing PREMIUM_PURCHASE)
- [x] `services/category_service.dart`, `schemas/category_schema.dart` (`validateCategory` throws `SchemaValidationError` with the yup messages)
- [x] `stores/category/category_state.dart` (state + all getter.js getters) and `category_notifier.dart` (`categoryProvider`; every action; `CategoryNotifier.onCategoryEdited` hook = transactionStore.updateTransactionsOnCategoryEdition, **set it in Phase 5**)
- [x] `sync_service/categories.dart` (`categoriesInitialSync`), registered in `app.dart` as group 1 `categories` + reload `categories`
- [x] `main_layout.dart` calls `reloadAppData()` on mount (main.layout.vue setup did), so registered stores load from the DB at startup
- [x] tests: `test/stores/category_store_test.dart` (ObjectId, seed load, add/duplicate/delete + default cleared, sub-category paywall for free users, tree/sort)
- [x] (session 4) `modules/balance_ledger/balance_ledger.dart`: 1:1 port of the 1.24.7 ledger (`getBalanceEffects` returns `BalanceEffect`s; JS `Number()` / `Math.round` / stable sort kept via the new `utilities/js_values.dart`: `jsNumber`, `jsTruthy`, `jsRound`, `jsNum`). `test/modules/balance_ledger_test.dart` = the upstream test (+ rounding and predicate cases).
- [x] (session 4) `stores/resource/` (state + notifier, 1.24.7 version): sort mode (`resource-sort-mode`), bank-logo migration (`bank-logo-migrated-resource-ids`), create (opening = typed balance, 2-wallet limit for free users), edit (keeps the stored balance), delete (soft for wallets, hard for contact-like records). Derived providers: `sortedResourcesProvider` (custom index / balance in main currency), `selectedResourceProvider`, `totalBalanceProvider`, `currencyGroupsProvider`. Hooks: `ResourceNotifier.onResourcesChanged` (SMS tracked numbers, Phase 13), `onWalletDeleted` (draft reconcile, Phase 13). `selectedResourceTransactions` waits for the transaction store (Phase 5). (`reportBalanceError` no longer exists upstream.)
- [x] (session 4) supporting files: `services/resource_service.dart` (SILENT), `schemas/resource_schema.dart` (`validateResource` / `isValidResource`), `utilities/bank_logo_utilities.dart`, `utilities/sms_extracter/detect_bank.dart` (`detectBankByCardNumber` only), `constants/resource_sort.dart` (generated), `composables/use_main_currency.dart` (`mainCurrencyProvider`), `idbStoreResource` now only adds when the id is new (like resources.js)
- [x] (session 4) `sync_service/resources.dart` registered as group 1 `resources` + reload `resources` (app.dart). Offline (no server list) it throws, so the sync counts as incomplete, like the JS.
- [x] (session 4) balance hooks, **wallet half**: `index_db/transactions.dart` `idbRebuildWalletBalances` (migrate / correct drift); `SyncRegistry.rebuildBalances` = wallet rebuild + resource reload; `needsBalanceMigration` = a wallet without openingBalance. **Contact half still open (Phase 10):** `idbRepointContactReferences`, `idbRebuildContactBalances`, the contact check of prepareBalances (`modules/contact_redirects/contact_redirects.dart` has `isReplacedContact` already), and pushing contacts after a migration.
- [x] (session 4) `stores/shared/shared_notifier.dart`: `defaultResourceProvider` / `defaultExpenseCategoryProvider` / `defaultIncomeCategoryProvider` + `commissionType` state (`setCommissionType`)
- [x] tests: `test/stores/resource_store_test.dart` (create + limit, schema message, edit/delete, idbStoreResource, bank logo once, sorting/defaults, wallet rebuild); **83 tests pass**, analyze clean
- [x] (session 4) shared sheets: `components/shared/currencies_bottom_sheet_component.dart` (95%, search with 500ms debounce, `mainOnly`, `isBankResource` greys out non-rial), `icon_palette_bottom_sheet_component.dart` (tabs آیکون / رنگ پس‌زمینه, sliding panels, 5-column grids, live `onIcon` / `onColor`), `title_display_component.dart`
- [x] (session 4) wallet forms: `composables/use_resource_form.dart` (`ResourceForm` ChangeNotifier = useResourceForm; balance typed with commas, Persian digits, no leading zero, max 15), `views/add_resource/` `add_resource_view.dart` (type sheet → form, back returns to the type sheet and keeps what was typed: one form per type per flow), `add_non_bank_resource.dart`, `add_bank_resource.dart` (card number → bank → logo/colour/name watchers, run from the setters only when the source changed), `resource_form_parts.dart` (full/square/no-handle/no-swipe sheet, `InputSideBox` = boxes as tall as the input, submit row, the balance-adjustment confirmation step). Components `resource_type_bottom_sheet.dart`, `balance_adjustment_modal.dart`, `resource_delete_button.dart`, `components/general/bank_selection.dart`
- [x] (session 4) `views/tools/resources/resources.dart` (registered): total in main currency + breakdown sheet (`currencies_breakdown.dart`), sort menu (`components/general/options.dart`), FLIP slide on sort-mode change, drag handles in custom mode (`ReorderableListView`, saved with `editResource` per moved index), transfer / add buttons. `components/view_component/dashboard/resource_component.dart` (`ResourceCard`, also for the dashboard in Phase 6)
- [x] (session 4) categories: `views/tools/category/category_list.dart` (registered): type switch, swipe right = edit / left = delete (`components/general/swipe_action.dart`), expansion with sub categories (draggable, edit/delete) + add-sub form, eye button = reorder mode with the CSS shake; `components/view_component/tools/categories/` `add_category.dart`, `edit_category.dart` (title typo دسسته‌بندی kept; deletes without asking, like Vue), `category_type_selector.dart`. `category-item.vue` has no users upstream: not ported.
- [x] tests: `test/views/resources_and_categories_test.dart` (add non-bank wallet through the type sheet incl. back/keep, validation, balance input rules, edit with read-only balance; bank card → melli logo/name; sort menu; category add / type switch / edit / delete). **87 tests pass**, analyze clean, check-fa clean
- Waiting on later phases (hooks, all null today):
  - `ResourceFormHooks.addBalanceAdjustment` (**Phase 5**, transactionStore.addBalanceAdjustment). Until set, an edited wallet's balance field is read-only, so no مغایرت‌گیری is needed.
  - `ResourcesHooks.openResourcePage` (**Phase 5/7**, `titled-transaction-list.vue` + resource-info: it lists the wallet's transactions). Until set, tapping a wallet opens its edit form directly. `openEditResource(context, resource)` is the edit-resource component for that page's edit button.
  - `ResourcesHooks.openTransfer` (**Phase 5**, transfer.vue). Until set, جیب به جیب opens a ComingSoon sheet.
  - `BankSmsHooks`: set in Phase 13 on Android (ensurePermissions, pickConversation, normalizePhoneNumber, setLatestProcessedTimestamp). Where they aren't, the bank form hides the SMS section and saves a wallet's SMS fields unchanged.
- Moved to **Phase 5** (only add/edit transaction use them): `components/shared/resource-bottom-sheet.component.vue`, `category-bottom-sheet.component.vue`, `add-transaction/resource-selection` + `category-selection` (also the settings default pickers), `resource-info.vue`, `titled-transaction-list.vue`
- Vue quirk: tapping a category row in Vue also threw inside `toggleCategoryExpansion` (called without an event), so only the arrow toggles; the port does the same without the error.
- [x] Phase 4 APK build

## Phase 5: transactions core (DONE, session 5)
- [x] `schemas/transaction_schema.dart` (`validateTransaction` / `validateTransfer`, yup messages in order), `services/transaction_service.dart` (SILENT)
- [x] `index_db/transactions.dart`: full port of indexDB/transactions.js (populated reads, `idbSaveTransactionWithBalances` = the one atomic write that moves balances, `idbRebuildContactBalances`, update/delete). `idbGetTransactions` moved here from simple_stores.
- [x] `stores/transaction/`: `transaction_state.dart` + `transaction_notifier.dart` (`transactionProvider`, `sortedTransactionListProvider`, `newerEffectsProvider`, `remainingBalanceProvider`, `firstTransactionProvider`; every local/server action incl. transfers, commission, `addBalanceAdjustment`, `importTransactions`, `getTransactionsInRange`). Hooks: `TransactionNotifier.checkForBudgetLimit` (**Phase 8**), `refreshContacts` (**Phase 10**). The filter-store getters (filteredTransactions, groupedTransactionsByDate, visibleGroups, report, lastSalaryTransaction, …) come with the filter store in **Phase 7**.
- [x] `sync_service/transactions.dart`, registered in app.dart as group 2 `transactions` (weight 45) + reload `transactions`. app.dart `_registerTransactionHooks`: `CategoryNotifier.onCategoryEdited` and `ResourceFormHooks.addBalanceAdjustment` are set (an edited wallet balance is now editable and saved as مغایرت‌گیری).
- [x] `main_layout.dart`: `reloadAppData` runs in a microtask (the transaction store sets `isLoading` synchronously, which Riverpod forbids during build)
- [x] shared pickers: `components/shared/selectable_tile.dart` (bordered row, `SelectedCheck`, `SheetTitle`), `commission_type_bottom_sheet_component.dart`, `frequent_categories_component.dart` (edge-to-edge chips via a layout delegate), `category_bottom_sheet_component.dart` (search, sub toggles; pen = manage → closes and pushes `categories`), `resource_bottom_sheet_component.dart` (wallet/contact tabs, search keeps the full height; **contact tab hidden until Phase 10 sets `ResourceSheetHooks.sortedContacts` / `openAddContact`**). `utilities/transfer_fee_utilities.dart`.
- [x] base widgets: `BaseTextInputNew` `readOnly` + `onTap` (the whole field opens a picker; key `field-<name>`), `BaseTabSwitcher.tabHeight`
- [x] add transaction: `views/add_transaction/add_transaction_controller.dart` (the state + every watcher of add-transaction-view.vue and main.component.vue as explicit steps: type → default category, currency rules, settlement conversion, commission follows amount/type) and `add_transaction_view.dart` (sheet route `add-transaction`, `extra` = prefill; `showAddTransaction(context, prefill:)` returns the saved snapshot)
- [x] tests: `test/stores/transaction_store_test.dart` (add/edit/delete balances + soft delete, commission, transfer + edit/delete, same-wallet / currency refusal, adjustment, schema messages, category edition), `test/views/add_transaction_test.dart` (fees, expense, transfer with commission + type change, type switch)
- [x] selection pages: `components/view_component/add_transaction/selection_header.dart`, `resource_selection.dart` (`showResourceSelection`; quirks kept: no search, the empty state's + adds a contact), `category_selection.dart` (`showCategorySelection`, 500 ms search debounce, sub toggles, optional "all" item). Settings default pickers use them; **`SettingsHooks.openResourceSelection` / `openCategorySelection` / `defaultName` removed** (only `toggleReminder` is left, Phase 9).
- [x] **multi-resource-selection moved to Phase 8** (budgets are its only users)
- [x] edit transaction: `components/view_component/transactions/edit_transaction/edit_transaction.dart` (`EditTransactionController` = edit-main watchers, `showEditTransaction`). Add and edit share `views/add_transaction/transaction_form.dart` (`TransactionFormModel` + `TransactionForm` layout).
- [x] transfer + edit-transfer: `components/view_component/tools/resources/transfer.dart` (`showTransfer`, `showEditTransfer`; one `TransferSheet`, the resource selection slides in). The wallets page calls it; **`ResourcesHooks` removed**.
- [x] wallet page: `components/shared/titled_transaction_list.dart` (grouped by day, newest first, pages of 5 days, day balance in the main currency + "تمام ارزها" details sheet, a row opens edit), `transaction_detailed_component.dart`, `selectedResourceTransactionsProvider`. `ResourcePage` in resources.dart: tapping a wallet selects it and opens the page; the corner pen = `openEditResource` (pops if the wallet was deleted). **resource-info.vue is dead code upstream (nothing imports it): not ported.**
- [x] tests: `test/views/transfer_and_selection_test.dart` (transfer, edit transfer + delete, resource selection, category selection, edit transaction, wallet page); resources test updated for the wallet page. **104 tests pass**, analyze clean.
- [x] check-fa (7 flags, all false positives: template text split around interpolations, and the "بستن" semantics labels)
- [x] Phase 5 APK build

## Goals (financial goals, اهداف مالی) — written in session 6 (client 1.25.2); automated tests pass in session 8; device test pending
- [x] data: `constants/goal_sort.dart` (generated style), `services/goal_service.dart` (SILENT), `schemas/goal_schema.dart` (`validateGoal` / `validateGoalEntry`, yup messages incl. yup defaults), `index_db/goals.dart` (goals + goal-entries helpers), `stores/goal/` (`goalProvider`; `activeGoals` by date or custom index, `goalById`, `activeGoalEntries`, `entriesOfGoal`; create / edit / reorder (only moved goals get a lastModified) / delete (soft, cascades to its entries) / entries CRUD; sort mode in localStorage `goal-sort-mode`), `sync_service/goals.dart` (`goalsInitialSync`, `goalEntriesInitialSync`; an unreachable server is skipped, not a failure), registered in app.dart as group 1 `goals` / `goalEntries` + reloads.
- [x] `utilities/goal_utilities.dart` (progress, remaining days, deadline texts, entry titles, `formatEntryTime`; `goalEntrySet` / `goalEntryUnset` = GOAL_ENTRY_TYPES), `composables/use_goal_savings.dart` (`goalSavingsProvider` → `GoalSavings`: sourceDetails, valueInCurrency, goalSources (stable sort, legend colours), goalSavedAmount, goalProgress, setAsideFrom, freeAmount). `goalDateComparable` in goal_state = jalaaliDateToComparable that returns null where JS gets NaN.
- [x] screens (`views/tools/goals/`): `goals.dart` (summary: total in main currency, active count, average progress; sort menu + FLIP; drag in custom mode; هدف جدید), `goal_item.dart` (+ `GoalProgressBar`, `formatGoalAmount`), `goal_progress_ring.dart` (CustomPaint), `add_goal.dart` (`showAddGoal` → `AddGoalResult`; `padGoalDate`), `goal_details.dart` (`GoalDetailsView(goalId)`; keeps showing the goal while its edit sheet deletes it, leaves when a sync deletes it), `goal_entry_form.dart` (`showGoalEntryForm`; limit frozen while the button animates), `goal_source_sheet.dart` (`showGoalSourceSheet`), `goal_delete_button.dart`. Routes `goals` and `goal-details` registered in views.dart.
- Waiting on later phases:
  - Phase 12 (assets): done, see there.
  - **Phase 6 (dashboard)**: the `goals` widget (`components/view-component/dashboard/widgets/goals.vue`).
- [x] tests: `test/views/goals_test.dart` (utilities, schema messages, store sort/reorder/edit, savings maths + delete cascade, goals page add flow, entry form limit + save). check-fa clean.
- [ ] user test + APK

## Phase 6: dashboard (written in session 6, client 1.25.2; automated tests pass in session 8; device test pending)
- [x] `views/dashboard/dashboard_view.dart` (registered for `/`): primary header with the books pill (total of every wallet in the main currency → wallets page; info → `currencyBreakdownListOf` breakdown, now shared in `currencies_breakdown.dart`), `BaseHeaderButton`s widgets-settings and account, `ResourceCarousel` (tap → `ResourcePage` slide 0.3s; کیف پول جدید → add-wallet flow); content 36px over the header: `PremiumFinishing` banner, the active widgets (user store `widgets`, saved with `patch`) or the no-widget hint. A widget's dots → `showActionBottomSheet` (reorder → dashboard settings, remove, quick-access settings) after the 300ms wait.
- [x] `views/dashboard/dashboard_widgets.dart`: `dashboardWidgetBuilders` (the widgetMap), `dashboardWidgetActions`, `PendingDashboardWidget`.
- [x] `views/dashboard/dashboard_settings_view.dart` (registered): active widgets (drag handle, minus) and the library (plus, appended).
- [x] components: `common/base/base_carousel.dart` (Flutter scroll physics instead of the hand-written momentum), `dashboard/resource_carousel_component.dart`, `dashboard/transaction_component.dart` (`DashboardTransaction`), `dashboard/banners/premium_finishing.dart` (+ `BannerCard`; `banners.premiumFinishingDismissed` in the user store), `dashboard/widgets/` `widget_card.dart` (+ `WidgetNoContent`), `quick_access.dart` (`quickAccessItems`, `openToolTile`), `latest_transactions.dart`, `most_spent_categories.dart` (`groupExpensesByHeadCategory`, `CategoryTransactionsPage`), `goals.dart`, `setting/layout.dart`, `setting/quick_access.dart`; `transactions/subcategories_bottom_sheet.dart`. `TitledTransactionList.header` (the default slot) added; `GoalProgressBar.height`.
- Not ported: the notifications panel of dashboard-view.vue (nothing opens it since its header button was removed upstream), the commented-out iphone-support banner and no-resource hint.
- Waiting on later phases (add to `dashboardWidgetBuilders`; 8, 9 and 10 are done): notes + due (11), my-assets + favorite-currencies (12, done), tx-messages (13).
- [x] tests: `test/views/dashboard_test.dart` (most-spent grouping, quick-access items, dashboard total/carousel/default + pending widgets/remove via the action sheet, latest + most-spent from the store, dashboard settings remove/add, quick-access settings toggles + the limit toast). check-fa clean.
- [ ] user test + APK
- Still open from Phase 3: pull-to-refresh in the main layout.

## Phase 7: transactions view (written in session 6, client 1.25.2; automated tests pass in session 8; device test pending)
- [x] `stores/filter/filter_notifier.dart` (`filterProvider`): the Pinia state as a Map, persisted to localStorage `filter` (pinia-plugin-persistedstate), started over when `version` isn't 3 (App.vue). Every action; `currentDateRange()`; `patchFilter` (the sheet's v-model edits), `ensureDates` (the sheet's immediate watcher), `lastSalaryChanged`, `resetToMonthlyIfNeeded` (checkFilterType), `switchPeriodType` also sets the date. `PeriodStore` = what the period strip moves (the budget filter implements it in Phase 8). `budgetFilter` kept in the state like the JS.
- [x] `stores/transaction/transaction_filter_getters.dart`: `filterTransactions` / `filteredTransactionsProvider`, `groupTransactionsByDate`, `transactionTotalReportOf` / `transactionTotalReportProvider`, `lastSalaryTransactionProvider`.
- [x] main layout: `syncWithResources` / `syncWithCategories` on every wallet/category change (deferred out of build) — the Phase 3 "filter sync" item.
- [x] components: `common/base/base_tab.dart`, `transactions/filter/periodic_filter_component.dart` (+ `periodDateIndication`), `transactions/filter/transaction_filters_component.dart` (`showTransactionFilters`; start day, custom range, period types (Plus except monthly), wallets / head categories / types), `utilities/number_to_persian_ordinal.dart`. `AllCurrenciesBalances` (titled list) made public; `CategoryTransactionsPage` takes `periodText` / `totalTextOf`.
- [x] `views/transactions/transactions_view.dart` (registered via `transactionsViewFor`, ?displayType=): list (5 days at a time, day balance with transfers' wallet change, (جزییات) per currency), statistics (fl_chart bar + doughnut 300px high, select expense/income, swipe-left hides a category, tap → category transactions with the filter's dates), search (400ms debounce), menu. Helpers `transferBalanceChange`, `currencyBalancesOf`, `groupByCategory`.
- [x] `views/transactions/exporter.dart` + `modules/transaction_exporter/transaction_exporter.dart` (XLSX via `excel`, PDF via `pdf` with IranYekan, saved under documents/backup and shared with `share_plus`; `restoreFromXLSX`).
- [x] `views/tools/import_tx/` `import_tx.dart` (registered; template shared from assets; `file_picker`; `checkImportRows`; creates missing categories; offers the statement مغایرت‌گیری), `tx_bottom_sheet.dart`, `transaction.dart`.
- [x] tests: `test/views/transactions_test.dart` (ordinals, filtering, grouping/report/transfer changes, period texts, filter store dates/shift/persist/version reset/wallet sync, import row checks, the page in both modes + the filter icon). check-fa clean.
- [ ] user test + APK. Check on a device: the charts' look, export + share, the file picker, the PDF's Persian text shaping.

## Phase 8: budgets (written in session 6, client 1.25.2; automated tests pass in session 8; device test pending)
- [x] data: `constants/budget_sort.dart`, `services/budget_service.dart` (SILENT), `schemas/budget_schema.dart`, `index_db/budgets.dart` (populated reads: the category record, or the static "all" one), `sync_service/budgets.dart` (registered as group 3 `budgets`, weight 5, + reload).
- [x] `stores/budget_filter/budget_filter_notifier.dart` (`budgetFilterProvider`, persisted to localStorage `budgetFilter`; monthly only; implements `PeriodStore`; `setPeriodType` = the settings + the page's periodType watcher).
- [x] `stores/budgets/budget_notifier.dart` (`budgetProvider`; pure helpers `budgetsInRange`, `budgetTransactions`, `populateBudget`, `currentMonthBudgetsOf`; providers `currentMonthBudgetsProvider`, `populatedBudgetsProvider`; add (2 a month for free users, duplicate refused), reorder / update (Plus), delete (soft), copyPreviousMonthBudgets (copies run without waiting, like the JS forEach), checkForBudgetLimit → `TransactionNotifier.checkForBudgetLimit` (set in app.dart). Kept from JS: the stored budget also carries `spent`.
- [x] screens: `views/budget/budget_view.dart` (registered), `components/view_component/budget/` `add_budget.dart` (+ `BudgetAmountHeader`, `BudgetSheetRow`), `edit_budget_amount.dart`, `budget_settings_component.dart`; `add_transaction/multi_resource_selection.dart` (a 95% sheet); dashboard `widgets/my_budgets.dart` (+ `currentBudgetPeriod`, registered in `dashboardWidgetBuilders`). `PeriodicFilter.hasShadow`.
- Waiting on **Phase 9**: `BudgetNotifier.createNotification` (notificationsStore.createNotification) — until then the 70%/90% warning is computed but not shown.
- [x] tests: `test/views/budgets_test.dart` (spent rules, range/sort/totals/texts, the widget month, the budget filter, the store's add/duplicate/limit/delete + the warning, the page and the widget). check-fa clean.
- [ ] user test + APK

## Phase 9: loans, installments, reminders (written in session 7, client 2.0.0; automated tests pass in session 8; device test pending)
- [x] data: `constants/loan.dart`, `constants/reminder.dart`, `schemas/loan_schema.dart`, `services/loan_service.dart` + `reminder_service.dart`, `index_db/loans.dart` + `reminders.dart`, `sync_service/loans.dart` (`loansInitialSync`, `remindersInitialSync`; group 1 + reloads in app.dart).
- [x] utilities: `loan_schedule_utilities.dart`, `loan_installments_utilities.dart`, `loan_overview_utilities.dart` (`summarizeLoan`, `daysFromToday`), `reminder_utilities.dart` (labels, sort, fire dates, loan/note/check/due occurrences, `toNotificationId`).
- [x] stores: `stores/loan/loan_notifier.dart` (`loanPaymentsByMonth`, `DuplicateLoanError`), `stores/reminder/reminder_notifier.dart` (`setTargetReminders`, permission state, `onAppResume`), `stores/notifications/notifications_notifier.dart` (budget warnings, daily transaction reminder).
- [x] `services/notification_service.dart` (flutter_local_notifications 23 + flutter_timezone + timezone; `onRoute` opens the tapped item) and `services/reminder_scheduler.dart` (single-flight `rescheduleReminders`, `ReminderSchedulerHooks`).
- [x] UI: loans page (`views/tools/loan/loan.dart`, installments month + loans tabs), `loan_detail.dart`, `components/view_component/tools/loan/*` (timeline, card, list, month, installment sheet, form sheet, repeat unit sheet), reminders (`reminder_widgets.dart`, `reminders_sheet.dart`, `reminders_field.dart`), `components/shared/summary_ring.dart`, `ProgressPie`; dashboard `my_installments` widget; the intro reminder step; settings daily reminder; `BudgetNotifier.createNotification` wired.
- [x] Android: POST_NOTIFICATIONS, exact alarms, boot receiver + scheduled notification receiver.
- [ ] user test + APK. Check on a device: notification permission flow, exact alarms on Android 12+, a reminder firing after reboot, tapping a notification opens its item.

## Phase 10: contacts and debts (written in session 7, client 2.0.0; automated tests pass in session 8; device test pending)
- [x] data: `constants/contact_sort.dart`, `constants/debt_sort.dart`, `services/contacts_service.dart` + `debt_service.dart`, `schemas/debt_schema.dart`, `index_db/contacts.dart` (`idbRepointContactReferences`), `sync_service/contacts.dart` (contacts group 1, debts group 2, + reloads).
- [x] `modules/contact_redirects/contact_redirects.dart` (complete), the contact half of the balance hooks in app.dart (repoint + `idbRebuildContactBalances`, contacts in `needsBalanceMigration`), `ResourceSheetHooks.sortedContacts` / `openAddContact` (the contact tab of the wallet sheet), `TransactionNotifier.refreshContacts`.
- [x] stores: `stores/contacts/contacts_notifier.dart` (`sortedContactsProvider`, sort mode, dues, `deleteContactDue`), `stores/debt/debt_notifier.dart` (`groupedDebtsProvider`, `payDebt`).
- [x] `utilities/contact_balances.dart` (consolidated balances, total in main currency, dues, next due), `utilities/debt_utilities.dart`.
- [x] screens: contacts page + add/edit contact, debts page (`views/tools/debt/debt.dart`), a contact's page (`single_debt.dart`, route `debt-contact`), add/edit debt, settle sheet (with money → transfer with a settlement; without → an offsetting record), due date sheet (with reminders), history row, debt exporter (`views/tools/debt/exporter.dart` + `modules/debt_exporter/`), `components/general/contact_selection.dart` + `contact_chip.dart`, dashboard `debts` widget.
- Fixed here and in the client (session 7): the export summary counted every debt record as debt, claims too. Kept from upstream: contact-selection's header add button (it calls a missing function) is left out.
- [x] tests: `test/utilities/debt_logic_test.dart` (balances, totals, next due, export rows and summary). Resource tests moved to the wallet detail page.
- [ ] user test + APK

## Phase 11: notes, checks, due page (DONE, session 8, client 2.0.0; device test pending)
- [x] Data: `constants/note`, `constants/check`, `schemas/{note,check}_schema`, `services/{note,check}_service`, `index_db/checks`, `sync_service/notes` (notes in group 1, checks in group 2), `utilities/due_sort_utilities`, `stores/note`, `stores/check`. The reminder scheduler gets the populated checks (`ReminderSchedulerHooks.getChecks`).
- [x] Notes: `views/tools/notes/` (tabs, date / priority / custom order, FLIP, drag, a ticked note leaves toward its tab; form sheet; priority sheet).
- [x] Checks: `views/tools/check/` (list, card, filters, status sheets, form, the check's page with its transaction and reminders).
- [x] Due: `views/due/` (page, day card, event tiles, grouping + search in `due_composable.dart`), `components/general/search.dart`.
- [x] Dashboard widgets `notes` and `due`. Still `PendingDashboardWidget`: assets, favorite currencies (12), tx-messages (13).
- [x] Shared by these screens: `components/general/flip_reorder.dart` (FLIP mixin, drag handle), `components/shared/form_fields.dart` (labelled boxes, date row, textarea, round buttons, add card), `views/due/due_day_heading.dart`.
- Dead upstream, not ported: `notes/note-detail-sheet.vue` and `check/check-item.vue` (imported nowhere), note-item's `hasIcon` card, status-selection's single select.
- Upstream bugs kept as they are:
  - A new note saved with «انجام شد» ticked is still added as to-do.
  - The dashboard's due widget doesn't list contacts' settlement dues (`debtDues`); a day with only those shows an empty card.
  - The dashboard's notes widget takes the latest due dates first, done notes included.
- Fixed in the client too, at the user's request: editing a check used to write the main currency on it without converting the amount. Now it keeps its own currency; toman/rial show and are typed in the main unit (like the loan form).
- Different on purpose: a dragged order shows at once and the store catches up; the due page keeps scrolling as a whole until the calendar finished closing (300 ms).
- Tests: `test/stores/note_check_store_test.dart`, `test/views/notes_checks_due_test.dart` (both phone sizes); the app harness moved to `test/support/app_harness.dart`.

## Phase 12: assets and exchange rates (DONE, session 8, client 2.0.0; device test pending)
- [x] Data: `constants/asset_sort`, `schemas/asset_schema`, `services/assets_service`, `index_db/assets` (assets + asset transactions; the rates were in `simple_stores` already), `sync_service/assets` (assets and custom rates in group 1, asset transactions in group 2), `stores/assets`.
- [x] Assets: `views/tools/assets/`: page (total, price refresh, order by value or by hand), the asset's page (`single_asset.dart`), one buy/sell form for adding and editing (`asset_transaction_form.dart`), unit price sheet, asset picker, custom rate form, choosing the two active assets once premium ended.
- [x] Rates: `views/tools/currency/`: `currency.dart` (favorites with their orders and dragging, all by category, search, refresh), `rate_lists.dart` (what the page and the asset picker share), `rate_row.dart`.
- [x] Dashboard widgets `my-assets` and `favorite-currencies`. Still `PendingDashboardWidget`: tx-messages (13).
- [x] Goals can set assets aside: the source sheet's asset tab is on, values come from the assets store (`goalAssetsProvider` and `goalAssetsEnabledProvider` are gone).
- [x] `layout/main_layout.dart` loads the rates and **the currencies' live rates** at start. The second was missing since Phase 1: wallets in foreign currencies were converted with the built-in rates.
- [x] Shared: `components/general/change_badge.dart`, `components/general/price_refresh.dart` (updatePrices and its button colour), `ReorderableCards` in `flip_reorder.dart`. `BaseButton`'s text now shrinks instead of overflowing.
- Dead upstream, not ported: the store's `updateAsset` and `groupedAssetsByKey`.
- Upstream bugs kept as they are:
  - Selling more than there is, in the add form, does nothing and shows nothing (editing does show the error).
  - Deleting an asset marks its buys and sells deleted without a new `lastModified`, so their deletion doesn't sync.
  - Deleting a buy whose amount was sold already leaves a negative amount.
  - The picked asset's unit doesn't reach the add form (it shows «واحد»), and the button is enabled before an asset is picked (saving then says it's missing).
  - Editing a custom rate with a dollar-like main currency rounds its price, even when only the name changed.
  - On an asset's own page, the form's asset box does nothing when tapped.
- Different on purpose:
  - A sync that changed the custom rates reloads the local ones; Vue fetches the server's list again and drops it.
  - A failed save of the active assets gives the button back; in Vue it loads forever.
  - Rate categories open at once, without the height animation (their rows are built lazily).
  - A custom rate's options sheet closes before the delete question opens.
- Tests: `test/stores/assets_store_test.dart`, `test/views/assets_test.dart` (both phone sizes). Adding and editing a custom rate needs premium, so only the refusal is tested automatically.

## Phase 13: bank SMS auto-import (DONE, session 8, client 2.0.0; device test pending)
- [x] Extractor: `utilities/sms_extracter/` (16 banks + templates + fallback, wallet match, `native_entry.dart`). Compared with the JS one on 18,068 generated messages: no differences.
- [x] Kotlin: `SmsReaderPlugin.kt` (channel `poolato/sms_reader`), `SmsStore.kt`, `SmsReaderBackgroundReceiver.kt` + `SmsExtractor.kt` (app closed: a headless engine runs `smsExtractorMain`, 8 s limit, then a notification)
- [x] `services/sms_reader_service.dart`, `stores/draft_transactions/`, `composables/use_draft_transactions.dart`; wired in `app.dart` (`_registerSmsHooks`)
- [x] Screens: tx-messages-list, tx-messages (settings), conversations sheet, info sheet, dashboard widget
- [x] tests: `sms_extracter_test`, `draft_transactions_store_test`, `sms_test`
- [ ] user test on a device: permission, picking a sender, an SMS while open and while closed, tapping the notification
- Different on purpose: the sync at start is skipped silently without Plus (in Vue nobody listens for the paywall yet at that point); the inbox is read off the main thread; one permission dialog answers every waiting caller; the listRecentMessages fallback and the unused draft code of tx-messages-view aren't ported; `flutter_deeplinking_enabled=false`, so only app_links handles `poolato://`.
- Upstream bugs kept 1:1:
  - a draft's amount is shown in the main toman/rial unit but labelled with the wallet's own (the saved value is right);
  - an SMS in toman isn't multiplied by 10 for a rial user;
  - the "renew" button opens the paywall with the loans' text.

## Phase 14: sync page, local backup, support, pull to refresh (DONE, session 8, client 2.0.0; device test pending)
- [x] `modules/local_backup/` (`backup_data`, `backup_storage`, `local_backup` = index.js, `last_backup`): the Vue app's file format both ways. A file made with the client's crypto-js restores here (`test/fixtures`), and crypto-js reads ours. Encryption runs in an isolate.
- [x] `LocalBackupStoragePlugin.kt` + `plugins/local_backup_storage.dart` (channel `poolato/local_backup_storage`): the folder the user picks (SAF); plus the public Documents folder's path and its permission (Android 10 and older), for @capacitor/filesystem
- [x] `views/tools/backup/{local,sync}/`, `views/tools/support/`, `components/general/{restore_backup_modal,loading_spinner,pull_to_refresh}.dart`, `components/shared/backup_file_item.dart`; `email` validation rule; the exit sheet's backup row
- [x] The sync service itself and the update modal were done in earlier phases
- [x] tests: `test/modules/local_backup_test.dart`, `test/views/backup_sync_support_test.dart`
- [ ] user test on a device: a backup in Documents and in a picked folder, share, restore (also a real file of the Vue app), pull to refresh, the support links
- Not ported: the web's backup storage and texts, `dashboard-sync` (desktop only), `cloud.vue` (an empty stub, nothing links to it), the support page's Telegram modal (nothing opens it).
- Different on purpose:
  - support links: the web page opens only when there is no app for the link (Vue always opened both);
  - the pull strip's text contrasts with the page's colour (in Vue it is white on #f7f7f7), and a pull can't start during a refresh;
  - the backup list's loading dots show (in Vue `--loading-size` is undefined, so they have no size);
  - any file can be picked for a restore (not every file manager knows .json); its content is checked;
  - a backup whose content is a list is refused (Vue would have emptied the database).
- Upstream look kept 1:1: the support form's icon is #fafafa on a nearly white box in the light theme.

## Phase 15: legacy importer + release hardening (code DONE, session 9; the import is untested on a device)
- **Legacy importer.** The first start after the update moves what the Vue app saved (IndexedDB `walletDB` + localStorage of the WebView's `https://localhost`) into drift / shared_preferences / secure storage. `LegacyImportPlugin.kt` (channel `poolato/legacy_import`) reads it in a hidden WebView and writes NDJSON to `noBackupFilesDir`; `modules/legacy_import/legacy_import.dart` imports it in one DB transaction and checks the record counts, so it is all or nothing; `views/legacy_import_view.dart` shows importing / failed (retry, or skip after a confirmation). `main.dart` runs it before the app starts. It runs once (native prefs `poolato_legacy_import`: done / skipped). The old data is not changed; logout and "delete data" remove it.
  - The old APK registers a **service worker** that answers every navigation on that origin with the old app. So the first attempt is `loadDataWithBaseURL` (no request); the second is an intercepted page. Network loads are blocked. 45 s without a sign of life = failed attempt.
  - It only works when the app is installed **over** the old one: same applicationId (yes) and the **same signing key**.
  - Between the update and the first start, old reminders don't fire.
- **Release build.** `android/key.properties` (gitignored: `storeFile` relative to `android/app`, `storePassword`, `keyAlias`, `keyPassword`) signs the release; without it the build warns and uses the debug key. R8 is on; `proguard-rules.pro` keeps the notification plugin's models (stored as JSON by field name) and the JavaScript bridge. Gradle's heap cap went from 8 GB to 3 GB (this machine has 8 GB).

## Review of all phases (session 9)
- Every `.vue` / `.js` file of the client was matched by name with the Dart code. What has no counterpart is: the desktop layout (below), web / PWA-only code (install page, service worker, web push, SEO), and files the client itself doesn't import or has switched off (the TWA warning modal).
- **Not ported on purpose: the desktop / tablet layout (≥ 1024px)**: sidebar, rows instead of cards, the month calendar on the due page, the import review pane, popup menus. The Vue APK shows it on a large tablet by width; Flutter shows the phone layout there.
- `guides` and `cloud` show ComingSoonView; upstream they are placeholders too and nothing links to them.
- Still open: per-page status bar colour (`usePageTopColor`), tests for logout and delete-data, and **the device tests of phases 6–15**.

## Reached goals (session 9, asked by the user; in the server, the Vue client and here)
- `isReached` (boolean, default false) on the server's goal model and on goals here (kept in the DB's `extras`, so no migration). **Deploy the server first**: an older server drops the field, and the mark doesn't reach the user's other devices.
- Goal page: "به این هدف رسیدم" / "برگرداندن به هدف‌های فعال". Goals page: reached goals are hidden behind "نمایش محقق‌شده‌ها (n)", like the settled loans, and are left out of the summary and of the dashboard widget. 
- Marking a goal as reached releases its money: one `unset` entry per source for all it holds, with `isRelease: true` (also in `server/models/goal-entry.js`). Taking it back removes those entries. A reached goal shows what it held then (the release entries' `valueAtTime`), grayed out, without the shares card; its history is read-only.
- The client's part is its commit `b81ab207`, already applied here.
- **Savings chart** on the goal page (client `goal-chart.vue` + `utilities/goal-timeline.utilities.js`; here `goal_chart.dart` + `goal_timeline_utilities.dart`): worked out from the goal's entries, nothing stored on the server. One point per day with entries, plus today for a goal that isn't reached; a hint in its place when there are no entries. Old prices aren't stored, so a gold / foreign currency source keeps the value recorded with its last entry. Changing a goal's currency now converts its entries' `valueAtTime` (`convertGoalEntryValues`).

## Plans that led to phases 9–15 (old notes)

Upstream changes from the 1.25.2 pull (session 6) that land in them (port the new versions directly):
- Goals: sort modes + drag reorder (`constants/goal-sort.js`, goal store actions/getters/state), goal-item, the dashboard `goals` widget (`components/view-component/dashboard/widgets/goals.vue`; the WIDGETS constant already has it).
- **Phase 9 (rewritten upstream):** `loan.vue`, new `loan-detail.vue` page (route `loan-detail` = `/tools/loan/:id`, already registered, ComingSoon), `components/view-component/tools/loan/` (loan-form-sheet with repeat periods + `repeat-unit-bottom-sheet`, installment-sheet, installments-month (monthly totals, swipe, overdue arrows), loan-card, loan-timeline, loans-list; add-loan / edit-loan / loan-element deleted), `schemas/loan-schema.js`, `stores/loan`, `sync-service/loans.js`, `constants/loan.js`, `utilities/loan-installments|loan-overview|loan-schedule.utilities.js` (`installments-checker.js` deleted). **Per-item reminders:** new `stores/reminder`, `indexDB/reminders.js` (the drift table exists since session 6), `sync-service/reminders.js` (group 1 + reload), `services/reminder.service.js` + `reminder-scheduler.js`, `utilities/reminder.utilities.js`, `constants/reminder.js`, `components/view-component/reminder/*` (field, sheet, card, row, add button, permission alert); App.vue runs `reminderStore.initialize()` at start and `onAppResume()` on resume; `notification.service.js` changed, `stores/notifications` lost its installment scheduling; `AndroidExactAlarmsPlugin` got a new method. Installments now use add/edit transaction with `forceCurrency` (already ported). Settings / intro: the installment toggle is PWA-only now (already reflected in settings; the intro reminder step is still a placeholder).
- Phase 10: contacts and debts pages rewritten (shared header, summary cards, `constants/contact-sort.js` / `debt-sort.js`, synced debts order, contact store sort state).
- Phase 11: notes redesigned (`note-detail-sheet`, `note-form-sheet`, per-note reminders, priority selection; add-note / edit-note / note-status-switch deleted), `sync-service/notes.js`; small changes to check.vue and due-elements.vue.
- Phase 12: assets page rewritten (shared header, summary card, `constants/asset-sort.js` + drag sort, assets store sort).
- Phase 13: tx-messages-list and messages/info.vue small changes.
- **New feature from the 1.24.7 pull: financial goals (اهداف مالی)**. Port it after Phase 5 (it needs resources, assets and transactions): `views/tools/goals/*` (goals, goal-details, add-goal, goal-entry-form, goal-item, goal-progress-ring, goal-source-sheet, goal-delete-button), `stores/goal`, `services/goal.service.js`, `schemas/goal(-entry)-schema.js`, `indexDB/goals.js` + `goal-entries.js`, `sync-service/goals.js` + `goal-entries.js` (register as group 1 `goals` / `goalEntries` + reloads), `composables/useGoalSavings`, `utilities/goal.utilities.js`. The routes, the tile, the icons and the DB tables already exist.

Upstream changes from the 1.24.3 pull that land in them (port the new versions directly):
- Phase 5: `stores/transaction/actions/local-actions.js` rewritten (−1000 lines, balances via the ledger), `indexDB/transactions.js` (+`idbRebuildWalletBalances`, `idbRebuildContactBalances`), add-transaction **new UI** (`main.component.vue`, uses the `success/error/info-container` tokens), `resource-selection.component.vue`
- Phase 10: contacts derive balances from transfers, contact-to-contact transfers, `modules/contact-redirects` (+test), `indexDB/contacts.js` (`idbRepointContactReferences`); old debt components deleted
- Phase 11: notes got status, priority (`--note-priority-*` → `palette.notePriority()`), sorting, search; due page search + highlighted date
- Phase 13: saderat SMS sample/handler change (`bank-sms-handlers.test.js`)

## Client sync log
The Flutter port follows `client` commit **7346959a** (develop, v2.2.2; Flutter is still 2.2.0+77). After the next pull, diff from there: `git -C <client> diff --stat 7346959a HEAD`, apply what touches ported code, and move this marker.
- 2026-12-31 (session 12; automated tests only, device test pending): 426b0bc2..7346959a (2.2.0 → 2.2.2). Applied:
  - **credit wallets have no settlement days**: a purchase in installments has `credit.dueOn` ('month-start', the default, or 'purchase-day'); monthly ones are due on the next month's 1st. Installments saved without `dueOn` count as due on their month's 1st. A bill is due with its first unpaid part.
  - **wallet form**: previous installments can't be entered anymore (an older wallet keeps its own); the monthly debt is due on the 1st or a month after a picked date (`opening.monthlyDate`).
  - **`base_expand.dart`** (`BaseExpand`, `columnWithGaps`): fields open and close smoothly in the wallet form and the credit purchase form.
  - **dashboard**: credit wallets are last in the wallets carousel (`credit_resource_component.dart`).
  - **service logos** (`assets/images/credit-wallet/`), the azkivam service, new presets, services in a sideways list.
  - Not applied: the carousel's desktop grid.
- 2026-12-30 (session 11; automated tests only, device test pending): 91af2c56..426b0bc2 (2.1.1 → 2.2.0). Applied:
  - **credit wallets**: add/edit form (`add_credit_resource.dart`, state in `credit_form.dart`), the wallets page's type filters and credit list, the wallet's page (`/tools/resources/credit/:id`: next bill and its payment, later bills, installment purchases, reminders, terms), purchases in the add and edit forms (`credit_repayment_field.dart`), monthly bills among the installments, payment reminders ('credit' target, 3 at most) also on the reminders page.
  - **dashboard**: the header's icons use the header icon color.
  - Flutter-only fixes: `PageLayout` gives the header no height limit (the loans page was pushed below the screen since session 10); the loans page and a check's page start under the header when they're short.
  - Tests: `credit_bill_test.dart` (the client's), `credit_wallets_test.dart` (screens), header height checked on every page in `phase_screens_test.dart`.
  - Not applied: `dashboard-sync`'s color (desktop only), server and web push parts. The client also had uncommitted work on the services' logos (`credit-wallet` images) at this point: port it once it's committed.
- 2026-12-30 (session 10; automated tests only, device test pending): 9beb3e4f..91af2c56 (2.0.0 → 2.1.1). Applied:
  - **page frame**: every page with a return header is on `PageLayout` (`layout/page_layout.dart`): content scrolls behind the header and fades (`scroll_fade.dart`); header buttons are `GlassContainer`s; the return header is one arrow + title pill that goes back.
  - **footer**: `floating_footer.dart`, icons only (tests: keys `footer-*`), tap or drag, only on `footerRoutes`. New footer and back icons.
  - **tools page**: the header sticks and fades.
  - **category page**: `/transactions/category/:id` (`category_view.dart`), opened from the statistics and the dashboard's most-spent widget with its own period; it no longer changes the transactions filter. My-budgets opens the budget's detail page.
  - Flutter-only fixes: the statistics doughnut is drawn like chart.js (`doughnut_chart.dart`: 80% cutout, rounded separate slices) instead of fl_chart; `base_select.dart` opened its menu one screen width away in RTL, so no option could be chosen.
  - Not applied: desktop layout, web push service worker, the `/notifications` page (unreachable upstream). `add_budget`, the debt form and `asset_transaction_form` keep their header in a column.
- 2026-12-28: free reminder limits, applied to both together (client `9beb3e4f`): `reminder_limit_utilities.dart`, one per loan/check/note/contact and one daily without premium. The PWA push list is web only, not ported.
- 2026-12-28 (session 9): a3b78972..83ed5b5b (20 commits). Applied:
  - **reminders**: daily reminders and the all-reminders page (`/tools/reminders`); the settings' shared sheets.
  - **contacts**: one form sheet for add and edit (`contact_form_sheet.dart`); the contact picker is always multi and can add a contact.
  - **categories**: one form sheet for add and edit (`category_form_sheet.dart`), icons in 16 groups.
  - **import**: the transaction sheet has tabs and a lazy list.
  - **transactions**: transfers to and from contacts count in the filters, statistics and list balances (`transfer_categories.dart`, `transaction_balance_utilities.dart`).
  - **pull to refresh**: animates back on every release.
  - Not applied: the desktop layout (see the review above), accessibility attributes, web push.
- 2026-12-27 (session 7): client `390bca90` (made here, on develop): the debt export summary counted claim records as debt; fixed in both.
- 2026-12-26 (session 7, written without the SDK; automated tests pass in session 8; device test pending): pulled ef255972..76cc5cbb (1.25.2 → 2.0.0). Applied to ported code: toman/rial shown, typed and summed in the main one of the two (`MainCurrency.toMainUnit` and friends, wallets / transactions / budgets / goals / dashboard / import / export), the budget detail page and full-page budget form (+ budget source sheet; multi-resource selection removed), the wallet detail page (route `resource-detail`; `ResourcePage` removed), quick-access settings page (route), the restyled bank selection, currencies sheet (main-unit badge), day currencies sheet, header button dot, `titleStart` on the return header, `OptionItem.disabled`, the category sheet's "all" option, `useTweenedNumber`. New phases written straight from 2.0: Phase 9 and Phase 10 (see above). Deviations: dashed borders drawn solid; the month-change card stagger is one block slide; a denied permission shows a toast instead of window.alert.
- 2026-12-23 (session 6, machine B, written without the SDK; **tested by the user: OK**): pulled 14670b38..ef255972 (23 commits, 156 files, 1.24.7 → 1.25.2). Applied to ported code:
  - version 1.25.2+72
  - **headers**: new `components/common/base/base_header_button.dart` (round 40px, `active` = success green, `hasShadow`); `BaseReturnHeader` rewritten (surface background, no shadow, back button on the right, ellipsised v-title-medium title, actions slot). Every page using it changes look automatically.
  - **icons**: 27 new outline icons + the thin-line `transfer` icon.
  - **categories page**: header buttons add / sort (green while reordering; the shake animation is gone), content padding 6/4.
  - **category store**: a head category no longer waits on the premium check; duplicate / schema / premium errors are `UserFacingError` (new `utilities/user_facing_error.dart`); an IDB write failure is reported. **add-category** reports and toasts (`افزودن دسته‌بندی ناموفق بود…`) only errors that aren't user-facing, and resets its fields to `honeydew` only after a success.
  - **transfer**: `transfer.vue` deleted upstream; جیب به جیب became "انتقال بین حساب‌ها" = add transaction opened on its transfer tab (`prefill: {type: 'transfer'}`). `components/view_component/tools/resources/transfer.dart` deleted (its edit half, edit-transfer.vue, was never imported upstream) and its two tests replaced by add-transaction tests.
  - **wallets page**: header add / transfer / sort-menu buttons (no shadows on this page), the total moved from the header into a summary card (موجودی کل کیف پول‌ها + (سایر ارزها) breakdown link + wallet icon), cards lost their shadow, bottom buttons swapped (add first) and relabelled.
  - **add / edit transaction**: `forceCurrency` (new `utilities/transaction-currency.utilities.js` port): no wallet is preselected, the currency shows the forced one, picking a wallet in another currency toasts why and saving is refused. `showAddTransaction(onTransactionAdded:)` gets the saved transaction too (`emit('transaction:added', snapshot, saved)`).
  - **tools page** redesigned: "ابزار" header with settings + account buttons, Plus card (`components/shared/plus_card.dart`, gold star with glow + shine, stops under reduced motion), tiles minus settings / import / passcode / categories / contacts / support; the premium tile is gone from TOOLS_TILES. `?currentPage=profile` handling removed (upstream only keeps it for the hidden notifications panel).
  - **account pages** (see Phase 3 note): account (profile row, Plus card, change password, support + website links, version, logout with sync-and-logout, or login), edit-profile (draft, initials avatar, locked phone, birthdate sheet, gender زن / مرد / بیخیال, save → toast + back), change-password (same rules, eye toggles, forgot link). The auth layout's close button goes to `account`.
  - **settings page** redesigned into sections of rows (SMS, app lock state, defaults with a round clear button, categories / people, daily reminder + its time picker while on, main currency, remaining balance, palette, sync / backup / import, delete data). The telegram / terms / version rows moved or went away upstream. The installment toggle is PWA-only upstream, so not shown. `SettingsHooks.rescheduleDaily` added.
  - **routes**: `account`, `edit-profile`, `change-password` (moved from the auth layout to /tools/account/password), `loan-detail` (/tools/loan/:id, ComingSoon); the `profile` custom page removed. Titles from routes.js.
  - **DB**: walletDB v16 `reminders` store (drift `schemaVersion` 3; `target` is a JSON column, the IDB index on `target.id` has no column yet: add one when the reminder store is ported).
  - **constants**: WIDGETS + `goals`; TOOLS_TILES without the premium tile (hand-edited in the generated files: the same output js2dart would give).
  - time picker `minuteStep` (a minute between steps shows the step before it); Paya fee cap 12,000 (was 1,200).
  - Not applicable to Flutter: the WebView fallbacks (scrollend / dvh / color-mix `@supports`), the loading spinner `viewBox` typo (the Flutter spinner is painted), the browser tab title, `@vitejs/plugin-legacy`, `is-premium-user`'s `'null'` check (`LocalStorage.isValidToken` already rejects it).
  - Land in later phases: see "Phases 6–15" (loans + reminders, notes, budget, assets, debts, contacts, goals, dashboard).
  - Tests: the profile smoke test became "tools → account → edit profile"; new: wallets summary + header transfer, transfer prefill + saved callback, forceCurrency, currency error messages, Paya cap. The two transfer-sheet tests were removed. Tested by the user: OK. check-fa clean on the new files.
- 2026-12-16 (session 4): pulled 7dc68ea5..14670b38 (31 commits, 97 files, 1.24.3 → 1.24.7). Applied to ported code:
  - version 1.24.7+68
  - **date picker redesigned** (`date_picker.dart` rewritten): month ‹ › and year ‹ › steppers; the labels open the new `components/shared/month_bottom_sheet_component.dart` / `year_bottom_sheet_component.dart` (1300 … current+10, newest first, centred on the selected year); Persian digits (`utilities/persian_digits.dart`); 40px round days (today outlined, selected filled); six-week min height; optional `title`. The "go to today" button and the Farvardin quirk are gone upstream. `calendar.vue` did not change, so the old grid (`JalaaliMonthPicker`) moved into `calendar.dart` unchanged.
  - **exit sheet** (`components/general/exit_app_bottom_sheet.dart`): back on the dashboard opens it instead of the double-back toast; a second back while it is open exits (`BackButtonListener`); sync row (logged in + syncActivation + premium) with the last-sync phrase; not dismissible while busy. The local-backup row came with Phase 14. New `utilities/get_time_difference_utilities.dart` (+ `parseStoredDate`, which also reads the Vue `Date.toString()` that `lastSyncDate` held) and `modules/local_backup/last_backup.dart` (`lastLocalBackupDate`).
  - **category store**:
    - new categories get `getNextSiblingIndex` (max sibling index + 1). The seeded adjustment category has index 99, so new head categories start at 100, same as Vue.
    - `reorderCategories(ordered)` writes only the moved records (`idbUpdateCategories`).
    - `categoryTree` leaves out the adjustment categories (`constants/adjustment_category_check.dart` = `isAdjustmentCategory`, hand-written because js2dart skips functions).
    - **frequent categories**: `utilities/frequent_categories_utilities.dart` (+ the upstream test ported), state `frequentCategoryIds` (localStorage `frequent-categories`), `frequentCategories(type)`, `refreshFrequentCategories()` (reads `idbGetTransactions`, added to simple_stores). The UI (`frequent-categories.component.vue`) comes with add-transaction in Phase 5.
  - **HTTP**: only a 401 with `error_code` INVALID_TOKEN / INVALID_ACCESS drops the token and goes to /login (`sessionErrorCodes`).
  - **profile**: sync-and-logout no longer logs out when the sync is incomplete (error toast instead).
  - **DB**: walletDB v15 stores `goals` + `goalEntries` (drift `schemaVersion` 2; `onUpgrade` creates the missing tables; every CREATE is IF NOT EXISTS).
  - **sync**: group 1 progress = 20 / number of tasks (goals + goalEntries join group 1 when the goals feature is ported).
  - **goals**: routes `goals` (/tools/goals) and `goal-details` (/tools/goals/:id) registered (ComingSoon); tools tile (constants regenerated); 6 new icons (goal, chevron-left, document-cloud, alt-arrow-down.outline, pen-2.outline, search.outline).
  - **edge-to-edge**:
    - `SystemUiMode.edgeToEdge` in main.dart; `applyTheme` only sets icon brightness and keeps the bars transparent (upstream dropped the navigation-bar colour).
    - Full-height screens pad their bottom: the bare routes (lock, intro, payment) and the auth shell via `_safeBottom` in routes.dart, plus the not-found view.
    - The numpad no longer adds the inset itself (it was doubled).
    - Footer bottom padding = max(24, 8 + inset).
  - Base sheet: `swipeToDismiss` (also on `BottomSheetPage` / `showPoolatoSheet`). `BaseSheetHeader.backgroundColor` (`--sheet-header-background`). Palette: `on-info-container` + new dark success/error/info containers.
  - Not applicable to Flutter:
    - the web scroll-snap fixes in base-bottom-sheet.vue (re-pinning on resize, smooth shrink);
    - the history-guard rework in useBackButton (web only);
    - SafeAreaPlugin.java / safe-area.utilities.js (Flutter has MediaQuery insets);
    - SEO / login meta, robots.txt, the manifest.
  - Land in later phases (port the new versions directly):
    - goals feature (new, see "Phases 5–15");
    - Phase 4: category-list redesign + `category-bottom-sheet`, `resource-bottom-sheet` (search + tabs), add-resource sheets with `swipeToDismiss: false`, balance-ledger changes;
    - Phase 5: the add/edit transaction redesign, frequent-categories component, commission type sheet, `transfer-fee`, `useForcedFocus` / `no-history-field-name`, stores/shared `commissionType`;
    - Phase 10: contacts actions.
  - Verified: analyze clean, **57 tests pass**. Changed tests: the date picker test was rewritten, and the profile smoke test now picks a day. New tests: frequent categories, time difference, sibling index / reorder, tree without the adjustment categories.
  - APK: see HANDOFF section 9.
- 2026-11-16 (session 3): pulled d9c67da5..7dc68ea5 (30 commits, 145 files). Applied to ported code:
  - version 1.24.3+64; `USE_BIOMETRIC`; `MainActivity` → `FlutterFragmentActivity`; launch/normal themes → `Theme.AppCompat.*` (+ `androidx.appcompat:appcompat:1.7.1`); new deps `local_auth` 3.0.2 + `local_auth_android` 2.3.0
  - **biometric unlock**: `utilities/biometric_utilities.dart`, `components/common/passcode_entry.dart` (shared pad + biometric button; lock view now uses it), `views/tools/passcode/verify_passcode.dart` (sheet route `verify-passcode`), passcode page asks for the current passcode before turning it off or changing it, biometric toggle; user store `biometricEnabled`. `biometricPromptActive` stops the re-lock-on-pause while the system prompt is open.
  - **initial sync overlay** after login (`components/general/initial_sync_overlay.dart`, `progress.dart` bar): user store `pendingInitialSync` (set by login); login no longer calls initialSync itself
  - **OTP resend** (`components/general/otp_resend.dart`) on signup confirm, reset password, reset-data-otp; user store `resendSignupCode()` (in-memory pending signup form). `OtpInput` now follows external value changes.
  - **sync**: `sync_diff.dart` (`diffForSync`, + JS tests ported), `idbPutMany`, categories sync uses both; orchestrator: single-flight `initialSync()` returning success, `syncProgress` (phases + weights), `rebuildBalances` / `prepareBalances` (hooks, see Phase 4), `reloadAppData()` returns a Future; main layout: `prepareBalances().whenComplete(autoSync)` + auto-sync on resume (**auto-sync is now ported**)
  - **HTTP**: "no connection" toast only when errorNotification.show; SILENT (= `showErrorNotification: false`) for app-info, premium-token, updateProfile, all category calls; category store sync failures no longer toast
  - constants regenerated: banks (saderat sample), default categories + **adjustment categories** (also in the DB's permanent categories), tools tile "کیف پول‌ها"
  - palette: `on-surface`, `on-surface-variant-low`, `success/error/info-container`, note priority colours
  - base sheet: `backgroundColor`, bottom safe-area padding; sheet header title = v-title-medium / on-surface
  - date utils: `getRelativeDayName`, `formatRelativeJalaaliDate`, `formatRelativeNumericDate`, `jalaaliDateKey` (+ node-generated vectors)
  - error reporter: `withBalanceStage` removed upstream (and here)
  - set-passcode: ignores a stale 300 ms timer after a digit was deleted
- Verified: flutter analyze clean, 42 tests pass. **APK not built** (user asked not to; the first build will download the local_auth/appcompat dependency tree, see HANDOFF section 9).
- Fixed while testing it: **router refresh race**. A user/unlock change right after a sheet's pop refreshed go_router before it had reported the new stack, so the popped sheet came back (verify-passcode and set-passcode sheets stayed open). User-store refreshes and unlocking are now deferred to after the next frame; locking stays immediate.

## Notes / decisions taken during work
- Number display: the Vue app prints Latin digits with commas (formatNumberWithCommas) and the IranYekan font draws them; same here.
- DB rows are Maps (like the JS objects) so store logic ports 1:1; columns exist per field for querying.
- Quirks ported as-is (session 2): the calendar (and, until its 1.24.6 redesign, the date picker) opens on **today's month** when the value is in Farvardin (`month - 1 || jToday.jm - 1`); a critical update modal cannot be dismissed at all; on the profile page the Android back button closes **without** saving (only the header arrow / "ثبت تغییرات" save).
- Tests: `app_smoke_test.dart` loads the real IranYekan font (`FontLoader`) because the default test font overflows fixed-height boxes; tests that land on the main shell call `_drainToasts` (the offline `/app-info` toast timer). The drift "database created multiple times" warning in the smoke tests is expected (one in-memory DB per test).
- Dart constant names kept from JS (e.g. `BANKS`, `TOOLS_TILES`); `icons.dart` exports `categories/faces/profile/tools` and `palette.dart` exports `colors`, so import them with a prefix when names clash.
