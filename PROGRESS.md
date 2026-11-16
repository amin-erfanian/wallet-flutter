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
- [ ] Spike: headless Dart SMS extraction from the BroadcastReceiver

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
- [x] layouts: `layout/main_layout.dart` (footer + back button: double-back exit on dashboard), `layout/auth_layout.dart`; `components/single_instance/the_footer.dart`
- [x] `main.dart`, `app.dart` (fa-IR RTL, theme from user store, system brightness, re-lock on background)
- [x] `views/coming_soon_view.dart` (placeholder for not-yet-ported routes), `views/not_found_view.dart`
- [x] base kit so far: base_icon, base_bottom_sheet, base_modal (`showBaseModal`), base_button, base_return_header, base_toggle, base_skeleton, base_choice (checkbox, radio), base_expansion, base_sheet_header
- [x] tests: 42 passing after session 3 (33 after session 2; session 1: 15 = cipher, converters, DB, intro flow, lock, main shell, paywall, set passcode; session 2 added jalaali/period utilities, pickers, update modal, profile flow, category store; session 3: sync diff, relative dates, OTP resend, passcode verify, initial sync overlay)
- Gradle: `android/build.gradle.kts` allprojects repositories now include the gvt1 redirector first (project-level repos override the init.d settings repos; without it `androidx.core:1.18.0` was not found)
- [x] (session 2) `libs/jalaali.dart`: 1:1 port of the jalaali-js algorithms (toJalaali/toGregorian/isLeap/monthLength, **no validation**, rolls over like JS), `jsDay()` (= JS getDay), `splitJalaali()` (= `split('/').map(Number)`). Not shamsi_date: that one throws on e.g. 1403/12/30 in a non-leap year.
- [x] (session 2) utilities: `jalaali_calculations.dart`, `get_formatted_date.dart`, `period_context_manager.dart` (contexts/ranges stay JSON Maps; lastSalary `from` can be `false`), `get_period_type_filter_range.dart` (takes lastSalaryDate/firstTransactionDate as params until the transaction store exists), `compare_jalaali_date_utilities.dart`, `remove_date_padding_utilities.dart`. Functions that read "now" take an optional `now:` for tests. Test vectors in `test/utilities/jalaali_test.dart` were produced by the real jalaali-js + the Vue utility files under node.
- [x] (session 2) `components/general/date_picker.dart` (`DatePicker` + shared `JalaaliMonthPicker`), `calendar.dart` (same grid, flags: no today button, arrows hidden in year/month view, row gap, due bullets), `components/common/custom_picker.dart` (snapping wheel, emits when scrolling settles), `time_picker.dart` (`TimeOfDayValue` record), `components/common/base/base_select.dart` (OverlayPortal dropdown + click-outside)
- [ ] base kit remaining: base-text-input-new, base-number-input, base-number-decimal, base-text-area, base-tab, base-slider, base-carousel, base-tooltip, base-chart (fl_chart), options (popup), loading spinners
- [x] Phase 1 APK build

## Phase 2: intro + user store + settings/palette/theme
- [x] `views/intro/intro_view.dart` (header, skip, stepper, fade out-in steps; steps are in-view state, not routes: they were a `<component :is>` stepper, not custom pages), `greetings.dart`, `theme.dart`
- [~] `reminder.dart`, `main_currency.dart`, `resource.dart`: placeholders (heading + next/back). Fill in: currency (Phase 4, currencies-bottom-sheet), resource (Phase 4, add-resource), reminder (Phase 9)
- [x] `views/tools/palette/palette.dart` (display mode radios + 6 palettes grid)
- [x] `views/tools/settings/settings.dart` (all sections). Hooks to connect later via `SettingsHooks`: main-currency sheet + default wallet/category pickers (Phase 4), reminders + time pickers (Phase 9)
- [x] Phase 2 APK build (same build)

## Phase 3: auth + profile + premium + passcode
- [x] `plugins/vee_validate/rules.dart` (custom + used built-in rules, fa messages, `validate(value, 'required|phoneNumber', label)`)
- [x] `components/common/base/base_text_input.dart` (BaseTextInput + BasePasswordInput), `components/general/otp.dart`
- [x] `sync_service/sync_service.dart` (initialSync/reloadAppData orchestrator; entity syncs register in `SyncRegistry` per phase)
- [x] views: login, signup, signup confirm (OTP), forget password, reset password, change password (+ `views/auth/auth_widgets.dart`)
- [x] lock: `views/lock_view.dart` (SHA-256 passcode, shake error, redirectPath) + `components/single_instance/numpad_keyboard.dart`; guard ON; re-lock on background (app.dart)
- [x] `views/tools/tools_view.dart` (profile header, account type/expiry, tiles; `?currentPage=profile` opens the profile route) + `components/general/profile_avatar.dart` (+ `assets/images/avatar/{male,female}.svg` extracted, shirt = currentColor = primary)
- [x] route `profile` (/tools/profile) registered as a custom page with SlideUpPage; the screen itself is still the placeholder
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
- [ ] main layout: pull-to-refresh, filter sync with resources/categories (with Phases 4/14)
- [x] passcode settings page `/tools/passcode` + sheet route `set-passcode` (choose/confirm slides) (tested end to end)
- [x] Phase 3 APK build (2026-11-16, session 2: profile + update modal in; `app-debug.apk` built in 214 s)

## Android project
- applicationId/namespace `ir.poolato_co.app.twa`, launchMode singleTask, `poolato://` deep link filter, INTERNET permission, https VIEW query (url_launcher)
- Launcher icons + splash (white + 200dp splash_logo) + `ic_stat_notification` copied from the Capacitor project
- `flutter_native_splash` REMOVED (its Android module needs platform 31; the splash is set by hand in launch_background.xml instead)

## Phase 4: wallets + categories + currency selection (STARTED, session 2)
- [x] `libs/object_id.dart`: `ObjectId().toHexString()` (bson-objectid replacement: 4-byte seconds + 5 random + 3-byte counter)
- [x] `utilities/js_array.dart`: `jsSorted` (stable, like JS sort; Dart's sort is not) + `compareByIndex` (missing index = "equal", like NaN in V8)
- [x] `modules/event_bus/event_bus.dart`: `PremiumPurchaseError` (what stores throw after publishing PREMIUM_PURCHASE)
- [x] `services/category_service.dart`, `schemas/category_schema.dart` (`validateCategory` throws `SchemaValidationError` with the yup messages)
- [x] `stores/category/category_state.dart` (state + all getter.js getters) and `category_notifier.dart` (`categoryProvider`; every action; `CategoryNotifier.onCategoryEdited` hook = transactionStore.updateTransactionsOnCategoryEdition, **set it in Phase 5**)
- [x] `sync_service/categories.dart` (`categoriesInitialSync`), registered in `app.dart` as group 1 `categories` + reload `categories`
- [x] `main_layout.dart` calls `reloadAppData()` on mount (main.layout.vue setup did), so registered stores load from the DB at startup
- [x] tests: `test/stores/category_store_test.dart` (ObjectId, seed load, add/duplicate/delete + default cleared, sub-category paywall for free users, tree/sort)
- [ ] **`modules/balance-ledger`** (new upstream, 285 lines): wallet balance = openingBalance + Σ transaction effects (`getBalanceEffects`, `isWalletResource`, `hasOpeningBalance`, `hasContactOpeningBalance`, …). Port it with `client/src/test/balance-ledger.test.js` as Dart tests. Wallet balances depend on it.
- [ ] `stores/resource` (the **new** version: actions.js shrank by ~150 lines and now goes through the balance ledger; state/getters gained fields): bank-logo migration (`bank-logo-migrated-resource-ids`), SMS tracked numbers (Phase 13 hook), reportBalanceError, draft-transactions. Plus `services/resource_service.dart` (SILENT calls), `schemas/resource_schema.dart`, `sync_service/resources.dart` (uses `diffForSync` + `idbPutMany`; register as group 1 `resources` + reload), `utilities/bank_logo_utilities.dart`, `constants/resource-sort.js` (new)
- [ ] Balance rebuild hooks: set `SyncRegistry.rebuildBalances` (idbRepointContactReferences + idbRebuildWalletBalances + idbRebuildContactBalances, then reload resources/contacts) and `SyncRegistry.needsBalanceMigration` once `indexDB/transactions.js` (Phase 5) and `indexDB/contacts.js` (Phase 10, with `modules/contact-redirects`) are ported. Until then they are null and do nothing.
- [ ] `stores/shared` getters (defaultResource / defaultExpenseCategory / defaultIncomeCategory) as derived providers
- [ ] wallet screens (new upstream versions): add-resource-type / add-bank-resource / add-non-bank-resource sheets (non-bank form redesigned, `composables/useResourceForm` changed), resources page (redesigned, sorting), `balance-adjustment-modal.vue` (new: correcting a balance records an "مغایرت‌گیری" adjustment transaction, see `constants/adjustment-categories`), currencies-breakdown, titled-transactions custom page, bank-selection, `components/view-component/tools/resources/*`
- [ ] category screens: category-list page, `components/view-component/tools/categories/*`, icon-palette sheet (restyled upstream), `components/shared/category-bottom-sheet.component.vue` (new)
- [ ] currencies-bottom-sheet (restyled upstream), `composables/useMainCurrency`; `components/common/base/base-tab-switcher.vue` (new base widget)
- [ ] fill placeholders: intro `main_currency.dart` + `resource.dart`; settings pickers via `SettingsHooks`
- [ ] Phase 4 tests + APK build

## Phases 5–15
Not started. See MIGRATION_PLAN.md. Upstream changes from the 1.24.3 pull that land in them (port the new versions directly):
- Phase 5: `stores/transaction/actions/local-actions.js` rewritten (−1000 lines, balances via the ledger), `indexDB/transactions.js` (+`idbRebuildWalletBalances`, `idbRebuildContactBalances`), add-transaction **new UI** (`main.component.vue`, uses the `success/error/info-container` tokens), `resource-selection.component.vue`
- Phase 10: contacts derive balances from transfers, contact-to-contact transfers, `modules/contact-redirects` (+test), `indexDB/contacts.js` (`idbRepointContactReferences`); old debt components deleted
- Phase 11: notes got status, priority (`--note-priority-*` → `palette.notePriority()`), sorting, search; due page search + highlighted date
- Phase 13: saderat SMS sample/handler change (`bank-sms-handlers.test.js`)

## Client sync log
The Flutter port follows `client` commit **7dc68ea5** (v1.24.3, versionCode 63; Flutter is 1.24.3+64). After the next pull, diff from there: `git -C c:\poolato\client diff --stat 7dc68ea5 HEAD`, apply what touches ported code, and move this marker.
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
- Quirks ported as-is (session 2): date-picker/calendar open on **today's month** when the value is in Farvardin (`month - 1 || jToday.jm - 1`); a critical update modal cannot be dismissed at all; on the profile page the Android back button closes **without** saving (only the header arrow / "ثبت تغییرات" save).
- Tests: `app_smoke_test.dart` loads the real IranYekan font (`FontLoader`) because the default test font overflows fixed-height boxes; tests that land on the main shell call `_drainToasts` (the offline `/app-info` toast timer). The drift "database created multiple times" warning in the smoke tests is expected (one in-memory DB per test).
- Dart constant names kept from JS (e.g. `BANKS`, `TOOLS_TILES`); `icons.dart` exports `categories/faces/profile/tools` and `palette.dart` exports `colors`, so import them with a prefix when names clash.
