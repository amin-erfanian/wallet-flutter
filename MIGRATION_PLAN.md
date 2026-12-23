# Poolato: Vue + Capacitor → Flutter (Android) migration plan

Source: `c:\poolato\client` (Vue 3 + Pinia + IndexedDB + Capacitor 8). v1.22.1 (versionCode 58) when this plan was written; v1.24.3 (63) since session 3, v1.25.2 (71) since session 6, see PROGRESS.md "Client sync log". Upstream added derived wallet balances (balance ledger) and biometric unlock after this plan; HANDOFF.md section 5 has the current order.
Target: `c:\poolato\flutter` (Dart package `poolato`; created as `client-flutter`, renamed after session 1). The Vue project is never modified.
Progress log: see `PROGRESS.md` in this folder (update it after every step).

## Approved decisions (2026-11-11)

| Topic | Decision |
|---|---|
| Palettes | Keep the 6 palettes (spring, coral, ocean, lavender, sunset, berry) × light/dark/system. **Spring is the default** (`#7fc97f` light, `#5a9367` dark). `#42b883` is not used. |
| Passcode lock | **Turn it ON**: the guard sends users to `/lock` when a passcode is set and the app isn't unlocked; it also locks again when the app resumes from the background. |
| Modals / action sheets / option menus | Imperative routes (`showDialog` / custom `PopupRoute`), not go_router names. Custom pages and bottom sheets **are** named go_router routes. |
| Folder | `c:\poolato\flutter` (was `client-flutter`) |
| Signing key | The user has the release key. **Same key + same appId `ir.poolato_co.app.twa`** → installs as an update → automatic data migration is possible. If a new key is used instead, the app must get a new appId/listing and automatic migration is impossible (only backup restore / server sync). The project is built with the same appId; that choice is made at release. |
| State | Riverpod 3 (no codegen). One Pinia store = one Notifier. Getters = derived Providers. |
| Local data | drift (SQLite) = IndexedDB replacement (offline-first source of truth). shared_preferences = persisted Pinia stores + localStorage keys. flutter_secure_storage = auth token (no expiry). |
| Env | `env/<flavor>.env` files (`APP_MODE`, `APP_PROVIDER`, `BACKUP_SECRET`), passed with `--dart-define-from-file=env/zarinpal.env`; read in `lib/config/env.dart` via `String.fromEnvironment`. Real files gitignored, `env/.env.example` committed. |
| Guest data on login | Merge, as today: `initialSync` last-write-wins on `lastModified`, local-only items pushed to the server. |
| Token | Never expires (server `jwt.sign` has no `expiresIn`). A 401 still clears it (same as now). |

## Machine network setup (from global CLAUDE.md)
- pub: `PUB_HOSTED_URL=https://pub.flutter-io.cn`, `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn` (Windows user env vars; set them explicitly in each shell).
- Maven: Google redirector via `~/.gradle/init.d/google-maven-redirector.gradle`. Backup: aliyun.
- Android SDK `C:\Android\Sdk`, Flutter `C:\flutter` (3.47.7 / Dart 3.13.5).
- Never commit mirror URLs in `pubspec.lock` (rewrite to pub.dev before committing).

## Folder mapping (`client/src` → `flutter/lib`)

| Vue | Flutter |
|---|---|
| App.vue, main.js | main.dart, app.dart (bootstrap) |
| layout/*.layout.vue | layout/main_layout.dart, auth_layout.dart, default_layout.dart (ShellRoute builders) |
| router/config/{routes,guards}.js | router/config/routes.dart, guards.dart |
| views/** | views/** (same folders, snake_case files) |
| components/common/base/* | components/common/base/* (shared UI kit) |
| components/common/icons/*.icon.vue | assets/icons/*.svg (extracted by script) + BaseIcon |
| components/{general,shared,single-instance,view-component} | same |
| stores/<name>/{state,actions,getters}.js | stores/<name>/{<name>_state,<name>_notifier,<name>_getters}.dart |
| indexDB/*.js | index_db/ (drift DB + one DAO file per IDB file, same function names) |
| services, sync-service, schemas, constants, utilities | same names |
| libs/http.js, libs/cipher.libs.js | libs/http.dart (dio), libs/cipher.dart (CryptoJS-compatible AES) |
| modules/* | modules/{event_bus,local_backup,transaction_exporter,debt_exporter,storage_manager} |
| plugins/* | plugins/{sms_reader,local_backup_storage}.dart (MethodChannels) |
| composables/* | composables/* (useBackButton → Navigator/PopScope; usePageTopColor → AnnotatedRegion) |
| assets/scss/themes | theme/ (ThemeData + PoolatoColors ThemeExtension) |
| test/*.test.js | test/*_test.dart |

## Screen / route inventory

### Real routes (same names/paths). Transition: fade 0.2s ease (all of them)
login /login · signup-view /signup · signup-confirm /signup/confirm · forget-password-view /forget-password · reset-password /forget-password/reset (auth layout; change-password moved to /tools/account/password in 1.25)
dashboard / · dashboard-settings /dashboard-settings · transactions /transactions · tx-messages-list /tx-messages-list · budget /budget · due /due · tools /tools · /tools/{account,account/edit,account/password,premium,categories,settings,sync,local,cloud,palette,resources,notes,loan,loan/:id,import-tx,support,assets,currency,contacts,debt,guides,passcode,check,goals,goals/:id} · tx-messages /tx-messages (main layout)
intro /intro · lock /lock · payment-success · payment-failed (no layout). unsupported/install: dropped (web only).
Guards: intro until hasSeenIntro; no token → resetLoginData; token + auth route → `/`; **passcode set & locked → /lock?redirectPath=…**.

### Custom in-page pages → named routes
Slide = translateX(100%→0), Cubic(0.54,0.35,0.29,0.99). Slide-up = translateY(100%→0), same curve.

| Route | From | Animation |
|---|---|---|
| ~~profile (/tools/profile)~~ | replaced in 1.25 by the real routes account (/tools/account), edit-profile (/tools/account/edit), change-password (/tools/account/password) | fade |
| notifications | dashboard | slide 0.3s |
| widget-settings | dashboard (quick-access settings) | slide 0.3s |
| titled-transactions | dashboard (0.3s); resources, budget, transactions, most-spent widget, my-budgets widget (0.4s) | slide |
| add-transaction-{resource,category,destination} | add-transaction sheet | slide 0.4s |
| edit-transaction-{resource,category,destination} | edit-transaction sheet | slide 0.4s |
| transfer-{resource,destination}, edit-transfer-{resource,destination} | transfer sheets | slide 0.4s |
| add-debts-{resource,destination} | add-debts sheet | slide 0.4s |
| debt-contacts | add/edit debt sheets | slide 0.4s |
| add-budget-{category,resource}, edit-budget-resource | budget sheets | slide 0.4s |
| intro/:step (welcome, theme, reminder, currency, resource) | intro | fade 0.3s ease out-in |

### Bottom sheets → named routes (`BottomSheetPage`)
Scrim #00000080 fades in over 0.3s ease. The sheet slides up translateY(100%→0) over 0.3s ease-in-out. Dragging down dismisses it: a full sheet after ≥45% drag, a percent-height sheet 40% past its size.
add-transaction (full) · edit-transaction (full) · add-resource-type (content, muted handle) · add-bank-resource / add-non-bank-resource (full, square, no handle; also edit) · transaction-filters (full) · subcategories (80) · transactions-exporter, debt-exporter (full) · all-currencies (content) · currencies-breakdown (content) · add-budget (95) · budget-settings (95) · edit-budget-amount (80) · transfer / edit-transfer (95) · add-category / edit-category (70) · ~~transfer / edit-transfer~~ (1.25: transfer = add-transaction on its transfer tab) · icon-palette (content) · add-contact / edit-contact (95) · contact-selection, bank-selection (full) · add-debt / edit-debt component (95) · add-debts / edit-debt view (full) · single-debt (full, square) · add-loan / edit-loan (full) · installments-status (70) · add-note / edit-note (full) · add-check / edit-check (full) · check-filters, check-status-selection (content) · date-picker-sheet (content) · add-asset-transaction, edit-asset-transaction, asset-selection, select-active-asset (full) · single-asset (full, square) · create-asset-value / edit-asset-value (content) · settings-resource-selection, settings-category-selection (95) · currencies-selection (95) · sms-conversations (95) · set-passcode (full) · premium-purchase paywall (full) · premium-gift, signup-premium (content) · receipt (content) · import-tx-sheet (full) · reset-data-otp (content)

### Imperative (not named)
- BaseModal (fade + scale 1.1→1, 0.3s ease-in-out): confirmation, restore-backup, update, user-price, loan payment confirm, loan date pickers, add-due, sync hint, pull-to-refresh hint.
- Action sheets (fade + translateY 100%, 0.3s ease-in-out): action-bottom-sheet, alter-bottom-action.
- options.vue → anchored PopupRoute.
- Back: overlays close first; dashboard uses double-back-to-exit with a toast; otherwise go back, or to dashboard.

## Store → provider
user→userProvider (prefs `user` + secure token) · application→applicationProvider · resource→resourceProvider · category→categoryProvider · transaction→transactionProvider · draft-transactions→draftTransactionsProvider · budgets→budgetsProvider · budget-filter→budgetFilterProvider (prefs) · filter→filterProvider (prefs, version 3 reset) · loan→loanProvider · installments→installmentsProvider · assets→assetsProvider · contacts→contactsProvider · debt→debtProvider · note→noteProvider · check→checkProvider · notifications→notificationsProvider · shared→derived Providers.
Premium limits stay in notifiers (2 wallets / loans / notes / cheques / budgets per month / assets; sub-categories, SMS, period filters, sync = Plus) → event bus `PREMIUM_PURCHASE` → paywall sheet. `isPremiumUser` = RS256 verify with the same public key.

## DB schema (IndexedDB walletDB v13, 16 stores → drift)
Every table: same key (`id`/`key`/`hash`), JS number→REAL, string→TEXT, nested/arrays→JSON TEXT, plus `is_deleted`, `last_modified`, and **`extras` JSON** for unknown fields (lossless round trip).
transactions, resources, categories (seed defaults + 4 permanent), budgets (date json), loans (paidPayments/paymentPeriod json), assets, asset_transactions, assets_value (key), custom_assets_value (key), currency (key + payload), contacts (arrays/maps json), debts, notes, checks, draft_transactions (payload json), processed_sms (hash, timestamp idx).
Prefs keys keep the localStorage names: token (secure), premium-token, theme, palette, currency, quickAccessTools, daily/installment reminder keys, lastSyncDate, currencyLastSync, dismissed-version, pending-client-errors, user, filter, budget-filter.

## Service worker → Flutter
Precache / CacheFirst → bundled assets. navigateFallback → go_router errorBuilder. SKIP_WAITING → `/app-info` check + update modal. Offline data → drift. Web push → no equivalent (local notifications only). notificationclick → flutter_local_notifications callback → router.

## HTTP
dio. Sends `Authorization: Bearer token` and `Access: premium-token`. Timeout 2 min. Unwraps `data.data ?? data`. A 401 clears the token and goes to /login. Toasts show `message.fa`. `errorNotification.show` → Options.extra. Base URL: prod `https://app.poolato-co.ir/api`, test `https://test.poolato-co.ir/api`, dev `http://10.0.2.2:3000`. Same endpoints and bulk PUT sync.

## Plugin mapping
@capacitor/app → PopScope/SystemNavigator/AppLifecycleListener/app_links · filesystem → path_provider · local-notifications → flutter_local_notifications + timezone + flutter_timezone · share → share_plus · status-bar/navigation-bar → SystemChrome/AnnotatedRegion · splash → flutter_native_splash · CapacitorHttp/axios → dio · AndroidExactAlarmsPlugin → permission_handler + flutter_local_notifications · SmsReaderPlugin + receiver → custom Kotlin plugin (same methods) · SmsExtractor (QuickJS) → Dart port + headless FlutterEngine · LocalBackupStoragePlugin → ported MethodChannel (SAF) · idb → drift · pinia → riverpod + shared_preferences · vue-router → go_router · jalaali-js → shamsi_date · chart.js → fl_chart · xlsx → excel · jspdf → pdf + printing · crypto-js → encrypt/pointycastle (EVP_BytesToKey, byte-compatible) · jose/jwt-decode → dart_jsonwebtoken · bson-objectid → own generator · vee-validate/yup → Form validators · vue3-toastify → toastification · vuedraggable → ReorderableListView · workbox → none.

## Existing user data migration
1. **Automatic** (same appId + key): on first launch, a hidden flutter_inappwebview loads `https://localhost/` (the Capacitor origin) with a request-intercepted migration page. It reads walletDB (all stores) and localStorage, then imports into drift and prefs in one transaction. The old files are kept. Needs a device spike: install 1.22.1, add data, upgrade.
2. **Restore old backup file** (`Backup.poolato.*.json`, CryptoJS AES) from the local-backup page.
3. **Server sync** for logged-in Plus users (optional one-time free migration sync needs a server change).

## Not portable 1:1
Web/PWA (Vue stays for web) · web push · sheet drag physics (same thresholds, not pixel-identical) · inner pages of partial-height sheets render on top of, not clipped inside, the sheet · chart/PDF/Excel visuals · SMS background extraction moves to Dart in a headless engine · dropped: unsupported/install, TWA warning modal, storage.persist, cloud stub, guides (hidden).
Known bugs ported as-is: notes route title "منابع مالی"; server Check.toJSON decrypts a missing `text` field; backup AES key moves to env (same value).

## Phases (each ends with `flutter analyze`, `flutter test`, `flutter build apk --debug --dart-define-from-file=env/zarinpal.env`)
0. Spikes: hello-world APK with all native deps through the mirrors; legacy IndexedDB read; headless Dart SMS receiver.
1. Skeleton: appId/signing/env, theme (6 palettes, IranYekan, RTL fa), go_router + layouts + page transition classes, base widget kit, SVG icon extraction, toast, dio, prefs, full drift schema + DAOs, event bus, error reporter, Jalali/number/toman utils.
2. Intro + user store + settings, palette and theme.
3. Auth + profile + premium (plans, paywall, payment deep link, premium token) + passcode/lock.
4. Resources/wallets + categories.
5. Transactions core (add/edit sheet + inner pages, balance logic, transfer, titled-transactions).
6. Dashboard + widgets + dashboard settings + notifications page.
7. Transactions view (filters, charts, search, Excel/PDF export, Excel import).
8. Budgets.
9. Loans/installments + reminders/notifications.
10. Contacts + debts.
11. Notes, cheques, due view, calendar.
12. Assets + exchange rates.
13. SMS auto-import (Kotlin plugin, receiver, Dart extractor + tests, drafts, tx-messages).
14. Sync service + local backup (incl. old backups) + support + update modal.
15. Legacy data importer + release hardening (versionCode 59+, R8, bazaar/myket/zarinpal builds, upgrade test from 1.22.1).
