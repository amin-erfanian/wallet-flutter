# Poolato Flutter migration: session handoff

> **To the next Claude session:** read this file first, then `MIGRATION_PLAN.md` (full plan + inventories) and `PROGRESS.md` (detailed checklist). Continue from "Next steps" below. Update this file and `PROGRESS.md` at the end of every work session.

Last updated: 2026-12-31 (session 12)

> **Session 6 ran on a different machine** (see section 6, "Machine B"): the repo is at `C:\Users\Server\Desktop\poolato\{client,wallet-flutter,server}` and **there is no Flutter SDK**. Session 6 code was written without the SDK; **the user then tested it on their side and reported it OK** (2026-12-23), and it was committed.

---

## 1. What the project is

- **Source app (read-only, never modify):** `c:\poolato\client`, Vue 3 + Pinia + IndexedDB + Capacitor 8, now **v2.2.2**. Persian RTL personal-finance app "Poolato". The user pulls new upstream work into it from time to time.
  - **The port follows client commit `7346959a`** (v2.2.2, develop; synced in session 12). After a pull, diff from there (`git -C <client> diff --stat 7346959a HEAD`), apply what touches already-ported code, then move the marker in PROGRESS.md "Client sync log". Port not-yet-ported features from the new source directly.
- **Server (read-only reference):** `c:\poolato\server` (Express + Mongoose). Models in `server/models`, routes in `server/routes`.
- **Target:** `c:\poolato\flutter`, Flutter Android app, Dart package `poolato`. It was created as `client-flutter` and renamed by the user before session 2; older notes may still say `client-flutter`. On machine B the folder is `wallet-flutter` next to `client`.
- The user sends commands from `c:\poolato`. The user's global CLAUDE.md describes blocked networks and mirrors (see section 6).

## 2. Decisions the user approved (do not re-ask)

| Topic | Decision |
|---|---|
| Palettes | Keep the 6 palettes (spring, coral, ocean, lavender, sunset, berry) × light/dark/system. **Spring is the default.** `#42b883` is not used anywhere. |
| Passcode lock | **ON** (it was commented out in the Vue guard). Re-locks when the app goes to background. |
| Modals, action sheets, option menus | Imperative routes (`showBaseModal`, `showActionBottomSheet`, popup). **Custom pages and bottom sheets are named go_router routes.** |
| Folder | `c:\poolato\flutter` |
| Signing key | User has the key. The project uses the same applicationId `ir.poolato_co.app.twa` so it installs as an update and the legacy IndexedDB can be migrated. The user may still pick a new key/listing; then automatic migration is impossible. Decide at release. |
| State | Riverpod 3 (no codegen). One Pinia store = one Notifier. |
| Storage | drift/SQLite (IndexedDB replacement, offline-first) + shared_preferences (localStorage / persisted Pinia) + flutter_secure_storage (`token`, `premium-token`; never expire). |
| Env | `env/<flavor>.env` with `APP_MODE`, `APP_PROVIDER` (zarinpal / bazaarpay / myket), `BACKUP_SECRET`; passed with `--dart-define-from-file`. Gitignored; `env/.env.example` is committed. The user should verify the values against their real Vue `.env`. |
| Guest data on login | Merge (same `initialSync` last-write-wins as Vue). |

## 3. Architecture (how the Flutter code is organised)

- `lib/` mirrors `client/src/` folder by folder, with snake_case file names. Mapping table: `MIGRATION_PLAN.md`.
- **Routes:** `lib/router/config/routes.dart` defines every route (same names and paths as Vue; titles in `routeTitles`). Screens are plugged in through registries in `lib/router/config/views.dart`:
  - `viewBuilders[RouteNames.x] = (state) => View()` for pages;
  - `sheetBuilders[RouteNames.x] = (state) => BottomSheetPage(...)` for sheet routes;
  - routes without an entry show `ComingSoonView(title)`.
  - Add new sheet routes with `_sheetRoute(...)` and custom pages with `_customPage(...)` in `routes.dart`, and new names in `route_names.dart`.
  - A sheet route cannot hand a value back to the page that opened it the way a Vue prop could (e.g. `isLoading`). When that matters, the sheet runs the store action itself (see `reset_data_otp.dart`).
- **Page frame:** `PageLayout(header:, builder: (context, insets) => ...)` in `lib/layout/page_layout.dart`. The page scrolls behind its header: put `insets` in the scroll view's padding, and end footer pages with `PageBottomSpace`. The footer is `floating_footer.dart`, shown on `footerRoutes`. In tests, scroll a target to the middle, not the top (the header covers it).
- **Transitions:** `lib/router/transitions.dart`:
  - `FadeTransitionPage`: 0.2s, used for all routes;
  - `SlidePage`: 0.4s, or 0.3s for dashboard pages, `Cubic(.54,.35,.29,.99)`, enters from the right;
  - `SlideUpPage`: 0.3s;
  - `BottomSheetPage`, which uses `PoolatoSheetRoute` in `components/common/base/base_bottom_sheet.dart`: sizes content / full / percent, the Vue drag thresholds, `showPoolatoSheet` for imperative use.
  - `kCssEase` = CSS `ease`; reuse it, don't redefine it.
- **Guards:** `lib/router/config/guards.dart`: intro, auth routes, passcode lock with `redirectPath`.
- **Router refresh timing** (`router/router.dart`): user-store changes and unlocking refresh go_router **after the next frame**, because they often follow a sheet's pop, and refreshing in the same tick brings the popped sheet back. Locking refreshes immediately. Keep this when adding refresh triggers.
- **Theme:** `lib/theme/`: every `--palette-*` token is in `palette_tokens.dart`; use `context.palette.primary` or `context.palette['token-name']`. `typography.dart` has every `typography()` level, `space(n)` = 4n px, and `Radii`.
- **DB:** `lib/index_db/index_db.dart`.
  - 16 tables from `TableSpec`s: same stores and keys as walletDB v13.
  - Each table has real columns plus an `extras` JSON column, and a lossless Map⇄row codec. Records stay Maps (`Rec` = `Map<String, dynamic>`, from `simple_stores.dart`), like the JS objects, so store logic ports 1:1.
  - No drift codegen: the tables are created in the `onCreate` hook.
  - `dbPromise` global is in `database_provider.dart`; tests swap it with `setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()))`.
  - The DAO functions keep the IDB names (`idbGetResources`, …) in `simple_stores.dart`. `deleteAllData()` = `deleteDatabase('walletDB')` (re-seeds default categories).
- **localStorage:** `lib/modules/storage_manager/local_storage.dart`: synchronous `localStorage.getItem/setItem/removeItem` and (new) `clear()`, same key names as Vue.
- **`window.location.reload()`** → `reloadApp(ref, router, location:)` in `utilities/reload_app.dart`: invalidates the user/application providers, runs `reloadAppData()`, then `router.go` so the guards run again.
- **HTTP:** `lib/libs/http.dart` (dio): same headers, unwrapping and 401 handling; throws `HttpError`. Error and "no connection" toasts only show when `showErrorNotification` is true (the default). JS `SILENT` = `showErrorNotification: false`; background calls (sync, startup fetches) use it.
- **Dates:** `lib/libs/jalaali.dart` is a 1:1 port of jalaali-js (no input validation, rolls over like JS). Use it, not shamsi_date. `splitJalaali()` = `str.split('/').map(Number)`; `jsDay()` = JS `getDay()`. Date utilities live in `lib/utilities/` (`jalaali_calculations`, `get_formatted_date`, `period_context_manager`, …). Functions that read "now" take an optional `now:` for tests.
- **IDs:** `ObjectId().toHexString()` in `lib/libs/object_id.dart` (bson-objectid replacement).
- **JS sort:** `jsSorted(list, compareByIndex)` in `lib/utilities/js_array.dart`. Dart's `List.sort` is not stable; JS's is.
- **Stores (pattern, see `stores/category/`):** `<name>_state.dart` = immutable state + getters (getters.js); `<name>_notifier.dart` = `<name>Provider` + actions with the same names. Premium limits: `eventBus.publish(AppEvents.premiumPurchase, key)` then `throw const PremiumPurchaseError()`. Schemas (yup) → `lib/schemas/*_schema.dart` with `validateX()` throwing `SchemaValidationError(message)`.
- **Constants:** `lib/constants/*` were GENERATED from the JS files with `js2dart.mjs` (section 7). Do not hand-edit; regenerate instead.
- **Icons:** `assets/icons/**.svg` (298, extracted from the `.icon.vue` files) + `BaseIcon('name', path: '/banks', size:, color:)`. `currentColor` follows `color`.
- **Event bus:** `lib/modules/event_bus/event_bus.dart`, same API. `PREMIUM_PURCHASE` makes the app push the `premium-purchase` sheet route.
- **JS values:** `utilities/js_values.dart` (`jsNumber` = `Number()`, `jsTruthy`, `jsRound` = `Math.round`, `jsNum` turns whole doubles into ints). Use them when porting numeric store logic.
- **Sync:** `lib/sync_service/sync_service.dart` is the orchestrator.
  - `SyncRegistry.group1/2/3` and `reloads` are **keyed Maps**: register with `SyncRegistry.group1['resources'] = () => …` (in `app.dart`, next to `profile` and `categories`). Group 2 keys must be `debts`, `checks`, `transactions`, `assetTransactions`, so the progress weights apply.
  - `initialSync()` is single-flight and returns whether every step succeeded. `syncProgress` (ChangeNotifier) drives the initial sync overlay.
  - After the groups, `rebuildBalances()` runs. It and `prepareBalances()` call the hooks `SyncRegistry.rebuildBalances` / `needsBalanceMigration`, which are null until the balance ledger is ported (Phase 4/5).
  - Entity syncs use `diffForSync` (`sync_diff.dart`) + `idbPutMany`.
  - `main_layout.dart` runs `reloadAppData()` on mount, then `prepareBalances()` → auto-sync (also on resume).
- **Biometric:** `utilities/biometric_utilities.dart` (local_auth). `MainActivity` is a `FlutterFragmentActivity` and the themes are AppCompat; both are required by local_auth. Tests can stub `debugIsBiometricAvailable` / `debugVerifyBiometric`.
- **Settings page:** some items are wired through `SettingsHooks` (in `views/tools/settings/settings.dart`): `toggleReminder` and `rescheduleDaily` (Phase 9). Fill those in when the related feature is ported.
- **Page headers (1.25):** `BaseReturnHeader` is the surface-coloured header with a round back button (`BaseHeaderButton`, 40px, `active` = green toggle, `hasShadow`); put actions in `appendCorner` as `BaseHeaderButton`s spaced `space(3)`. New pages use it; don't draw white icons on a primary header any more.
- **Account pages (1.25):** `views/tools/account/` (`account`, `edit_profile`, `change_password`, shared `account_input` / `account_avatar`) replace the old profile panel and `views/auth/change_password_view.dart`. Routes `/tools/account`, `/tools/account/edit`, `/tools/account/password`. Delete-data moved to settings (`delete_data.dart`). `PlusCard` (`components/shared/plus_card.dart`) is on the tools and account pages; its star loops, so widget tests that stay on those pages set `FakeAccessibilityFeatures(disableAnimations: true)` (the card honours reduced motion).
- **Credit wallets (2.2):** a wallet with `type: 'credit'`. Its balance is what's owed, as a negative number, so `sortedResourcesProvider` (totals, pickers) leaves it out; use `creditWalletsProvider`. Bills are never stored: `getCreditStatement` (`utilities/credit_bill_utilities.dart`) works them out from the transactions, and `creditStatementsProvider` has one per wallet. A purchase keeps its plan in the transaction's `credit`; its down payment is a separate transfer with `credit: {purchaseId}`, kept in step by `addCreditPurchase` / `editCreditPurchase` / `deleteDownPayments`. `credit` is stored in the `extras` column (no schema change). `CreditRepaymentField` writes into the form model's `repayment`.
- **`UserFacingError`** (`utilities/user_facing_error.dart`) = JS `error.isUserFacing`: the error already told the user (toast / paywall), so callers don't report or toast it again. `PremiumPurchaseError` and `SchemaValidationError` implement it.
- **`forceCurrency`** on `showAddTransaction` / `showEditTransaction` (`utilities/transaction_currency_utilities.dart`): only wallets in that currency can be used (loan installments, Phase 9). `showAddTransaction(onTransactionAdded: (snapshot, saved) …)` hands back the saved transaction with its id.

## 4. Done so far

**Session 1:** Phase 0 (spikes, except the two device spikes), Phase 1 (foundation), most of Phases 2 and 3. Details in `PROGRESS.md`.

**Session 2 (2026-11-16):**
- **Jalali date stack:** `libs/jalaali.dart`; utilities `jalaali_calculations`, `get_formatted_date`, `period_context_manager`, `get_period_type_filter_range` (takes lastSalaryDate / firstTransactionDate as params until the transaction store exists), `compare_jalaali_date_utilities`, `remove_date_padding_utilities`. Checked against vectors generated by the real jalaali-js and the Vue utility files under node.
- **Pickers:** `components/general/date_picker.dart` (`DatePicker` + shared `JalaaliMonthPicker`), `calendar.dart` (due bullets), `components/common/custom_picker.dart` (snapping wheel), `time_picker.dart`; plus `components/common/base/base_select.dart`.
- **Profile page (Phase 3 done):**
  - `components/view_component/tools/profile/profile.dart` is registered for `RouteNames.profile`.
  - Name, gender, birthdate; submit; logout with optional sync first; delete data.
  - New sheet route `reset-data-otp`.
  - Profile sync registered in sync group 1 (it was missing).
- **Update modal:** `components/general/update_modal.dart`, run from `main_layout.dart` on mount.
- `showConfirmationModal` now stays open when `onConfirm` throws.
- **Phase 3 debug APK built.**
- **Phase 4 started (category data layer):** `ObjectId`, `jsSorted`, `PremiumPurchaseError`, `services/category_service.dart`, `schemas/category_schema.dart`, `stores/category/*`, `sync_service/categories.dart` (registered).
- **Tests:** 33 passing (`flutter test`); `flutter analyze` clean.
- Final debug APK rebuild with all of the above: OK.

**Session 3 (2026-11-16): applied the client pull 1.22.1 → 1.24.3** (`d9c67da5..7dc68ea5`, 30 commits, 145 files) to the ported code. Full list in PROGRESS.md "Client sync log". Highlights:
- **Biometric unlock:** local_auth, `PasscodeEntry`, the `verify-passcode` sheet. The passcode page now asks for the current passcode before turning it off or changing it.
- **Initial sync overlay** after login.
- **OTP "ارسال مجدد"** on three screens.
- **Sync:** `diffForSync`, `idbPutMany`, single-flight sync with progress, balance-rebuild hooks; auto-sync ported.
- **HTTP:** SILENT background calls.
- **Data, theme and dates:** adjustment categories; new palette tokens; base sheet safe-area padding; relative-date helpers.
- **Version** 1.24.3+64.
- **Fix:** a router refresh race that re-opened popped sheets.
- **Tests:** 42 passing; analyze clean. The APK was not built this session (see section 9).

**Session 4 (2026-12-16): applied the client pull 1.24.3 → 1.24.7** (`7dc68ea5..14670b38`, 31 commits, 97 files). Full list in PROGRESS.md "Client sync log". Highlights:
- **Date picker redesign**, with new month and year bottom sheets. The old grid now lives only in `calendar.dart`.
- **Exit sheet** on back from the dashboard; the backup row came with Phase 14.
- **Category store:** sibling index, reorder, hidden adjustment category, frequent categories.
- **HTTP:** a 401 ends the session only for INVALID_TOKEN / INVALID_ACCESS.
- **Profile:** sync-and-logout aborts when the sync is incomplete.
- **DB v15:** goals + goalEntries tables; drift `schemaVersion` 2 with `onUpgrade`.
- **Goals:** routes, tile and icons in place; the feature itself is queued after Phase 5.
- **Edge-to-edge** with transparent bars; safe-area bottom padding on full-height screens.
- Smaller changes: `swipeToDismiss`, `BaseSheetHeader.backgroundColor`, palette `on-info-container`.
- **Version** 1.24.7+68.
- **Tests:** 57 passing after the sync; analyze clean.
- **Then the Phase 4 data layer:** `modules/balance_ledger` (+ the upstream test), `stores/resource` (1.24.7), resource service/schema/sync, bank logos, `useMainCurrency`, `stores/shared`, `idbRebuildWalletBalances` wired into `SyncRegistry.rebuildBalances` / `needsBalanceMigration` (wallets only). **83 tests pass**, analyze clean.
- **Then the Phase 4 screens (Phase 4 DONE):** shared currency / icon-palette / title-display sheets, the wallet add/edit flow (`ResourceForm`, type sheet, bank and non-bank forms, bank selection, balance-adjustment modal, delete button), the wallets page (sorting, drag reorder, breakdown, options menu), the categories page (swipe actions, sub categories, add/edit sheets), the intro currency + wallet steps and the settings main-currency picker. **87 tests pass**, analyze clean, Phase 4 debug APK built.

**Session 5 (2026-12-16): Phase 5 (transactions core) DONE.** Transaction schema/service/IDB/store/sync, the hooks into categories and wallet balance adjustment, the shared pickers (category, resource, commission type, frequent categories), add transaction, edit transaction (shared `TransactionForm`), the selection pages (settings defaults use them), transfer + edit transfer, and the wallet page (titled transaction list + transaction detail). `SettingsHooks` (except `toggleReminder`) and `ResourcesHooks` are gone. multi-resource-selection moved to Phase 8; resource-info.vue is dead code upstream and was not ported. **104 tests pass**, analyze clean, Phase 5 debug APK built. Details in PROGRESS.md (Phase 5).

**Session 6 (2026-12-23, machine B, no Flutter SDK): applied the client pull 1.24.7 → 1.25.2** (`14670b38..ef255972`, 23 commits, 156 files) to the ported code. Full list in PROGRESS.md "Client sync log". Highlights: round-button page headers, redesigned tools / settings pages, profile → account / edit-profile / change-password pages, Plus card, transfer now = add transaction on its transfer tab (`transfer.dart` deleted), wallets summary card, `forceCurrency`, DB v16 `reminders` table, 27 new icons, time picker `minuteStep`, Paya fee cap 12,000. Version 1.25.2+72. Tests were updated and added, **but nothing was compiled or run** (no SDK; Google storage / pub.dev / GitHub were blocked from that network, so it could not be installed either). No phase was started.

**Session 6, part 2 (2026-12-23): the financial goals feature** (queued after Phase 5), from the 1.25.2 source: data layer (`constants/goal_sort`, `services/goal_service`, `schemas/goal_schema` (goal + entry), `index_db/goals`, `stores/goal`, `sync_service/goals` registered as group 1 `goals` / `goalEntries` + reloads, `utilities/goal_utilities`, `composables/use_goal_savings`) and screens (`views/tools/goals/`: goals page with summary, sort menu + FLIP + drag reorder, goal card, progress ring, add/edit sheet, details page, entry form, source sheet, delete button), routes `goals` / `goal-details` registered. Assets as a source came with Phase 12. The dashboard goals widget waits for Phase 6. Written without the SDK; **not yet tested by the user**.

**Session 6, part 3 (2026-12-23): Phase 6 (dashboard)** from the 1.25.2 source: the dashboard page (total + breakdown, round settings/account buttons, wallet carousel, premium banner, widgets in the user's order with their action sheet), dashboard settings (reorder / remove / add widgets), quick-access settings, and the widgets latest transactions, most-spent categories (+ the category transactions page and `subcategories_bottom_sheet`), goals and quick access. **The other widgets wait for their phases** through `dashboardWidgetBuilders` in `views/dashboard/dashboard_widgets.dart`; until then they show `PendingDashboardWidget` (their name + the coming-soon line) so they can still be moved or removed. Written without the SDK; **not yet tested by the user**.

**Session 6, part 4 (2026-12-23): Phase 7 (transactions view)**: the filter store (`stores/filter`, persisted to localStorage `filter`, reset when its version isn't 3; `PeriodStore` interface for the period strip), the filter getters (`stores/transaction/transaction_filter_getters.dart`), the period strip + full filter sheet, the transactions page (list by day with day balances, statistics with fl_chart bar + doughnut, category drill-down, search), the exporter (XLSX via `excel`, PDF via `pdf`, shared with `share_plus`) and the Excel import page. The main layout now syncs new wallets/categories into the filter. Written without the SDK; **not yet tested by the user**.

**Session 6, part 5 (2026-12-23): Phase 8 (budgets)**: budget filter store (monthly only, persisted to `budgetFilter`, implements `PeriodStore`), budgets store (populated budgets, spent per budget, sort by spent share or by hand, 2 budgets a month for free users, copy last month, the 70%/90% warning through `BudgetNotifier.createNotification` (Phase 9)), budget IDB/service/schema/sync (group 3), the budget page, the add / edit-amount / settings sheets, multi-resource-selection, and the dashboard's my-budgets widget. Written without the SDK; **not yet tested by the user**.

**Session 7 (2026-12-26, machine B, no Flutter SDK):** applied the client pull 1.25.2 → 2.0.0 (`ef255972..76cc5cbb`; toman/rial in the main unit everywhere, budget detail page, wallet detail page, quick-access settings page, restyled sheets; version 2.0.0+74), then wrote **Phase 9** (loans, installments, per-item reminders, local notifications) and **Phase 10** (contacts, debts, a contact's page with settle / due dates / history, debt export, dashboard debts widget, the contact half of the balance hooks). Checked by reading only (brackets, Persian text, imports); **nothing was compiled or run**. Tests changed: the wallet page tests now go through the wallet detail route (`ResourcePage` is gone; `BaseReturnHeader`'s back button has the key `return-header-back`); new `test/utilities/debt_logic_test.dart`. At the user's request the debt export summary was also fixed in the **client** (`390bca90` on develop: claim records were counted as debt) and the same way here.

**Session 8 (2026-12-27, with the SDK):** compiled and tested everything from sessions 6–7. Fixed 11 compile errors and these runtime bugs: editing a transaction without a currency opened with the amount 0 (`convertTypedAmount`); the transactions page and a contact's debt page had a stretch `Row` in a scroll view (layout crash); the goal entry form crashed (`BaseTabSwitcher`'s LayoutBuilder has no intrinsic height); the dashboard first read `ref` in `dispose()`. `_Rec` typedefs in public APIs became the shared `Rec` (`utilities/rec.dart`). New `test/views/phase_screens_test.dart`: the real app with data, every page of phases 6–10 and the main loan / debt / contact / budget sheets on two phone sizes. **Analyze clean, 150 tests pass, debug APK built. Not checked on a device yet.**

**Session 8, part 2 (2026-12-27): Phase 11 DONE** (notes, checks, the due page with its calendar and search, the notes and due dashboard widgets), from client 2.0.0. Upstream bugs found and kept are in PROGRESS.md (Phase 11); the check currency bug is fixed here and in the client. Screens were also rendered to images and looked at. **Analyze clean, 165 tests pass, debug APK built. Not checked on a device yet.**

**Session 8, part 3 (2026-12-27): Phase 12 DONE** (assets, their buys and sells, exchange rates with favorites and custom ones, the my-assets and favorite-currencies widgets, assets as a goal's source), from client 2.0.0. The app now also loads the live currency rates at start, which was missing until now. Upstream bugs found and kept are in PROGRESS.md (Phase 12). Screens were also rendered to images and looked at. **Analyze clean, 179 tests pass, debug APK built. Not checked on a device yet.**

**Session 8, part 4 (2026-12-27): Phases 13 and 14 DONE** (bank SMS auto-import; local backup, sync and support pages, pull to refresh), from client 2.0.0. Backup files work both ways with the Vue app. Upstream bugs found and kept are in PROGRESS.md. **Analyze clean, 258 tests pass, debug APK built. Not checked on a device yet.**

**Session 9 (2026-12-28): client sync a3b78972..83ed5b5b and Phase 15 DONE** (legacy importer, release signing config, R8 rules), plus a review of all phases (PROGRESS.md). **Analyze clean, 277 tests pass, release APK built (see section 9). Not checked on a device yet.** After that APK: reached goals and the savings chart (also in the server and the client; see PROGRESS.md; 287 tests pass), so the APK must be rebuilt.

**Session 10 (2026-12-30):** applied the client pull 2.0.0 → 2.1.1 (new page frame, floating footer, category page; list in PROGRESS.md), redrew the statistics doughnut like the client's and fixed `BaseSelect` in RTL. Main screens were rendered to images and looked at. **Analyze clean, 293 tests pass. No APK built, not checked on a device.**

**Session 11 (2026-12-30):** applied the client pull 2.1.1 → 2.2.0 (credit wallets; list in PROGRESS.md). Fixed two layout bugs, the first from session 10: on the loans page the header took the whole height, so the content was below the screen, and short pages (loans, a check's page) were centered instead of starting under their header. The new screens were rendered to images and looked at. **Analyze clean, 318 tests pass. No APK built, not checked on a device.**

**Phase status:** 0–15 and goals: code done, automated tests pass; 6–15, goals and the 2.0.0 syncs still need the user's device test.

**Session 12 (2026-12-31):** applied the client changes 2.2.0 → 2.2.2: credit wallets without settlement days, their logos, dashboard cards and form animations (list in PROGRESS.md). No APK built; device test pending.

## 5. Next steps, in order

0. **Before a release:** (a) `android/key.properties` with the key of the published app (see PROGRESS.md, Phase 15), then rebuild; (b) **test the legacy import on a real device**: the old APK with real data, then this one installed over it, both signed with the same key; compare balances, transactions, reminders, login and settings; also a user who never logged in, and an update without network.
1. **The user's device test:** Phase 9 notifications (permission, exact alarms, reboot, tapping one), Phase 7 charts / export / file picker / PDF text, Phase 8 drag and swipe, the Phase 10 pages; Phase 11: ticking and dragging notes, dragging checks, a check's transaction, the due calendar's scroll to a day, note and check notifications; Phase 12: the price refresh against the real server, dragging assets and favorites, a premium account's custom rates; Phase 13: the SMS permission, picking a sender, an SMS while the app is open and closed, tapping its notification; Phase 14: a backup in Documents and in a picked folder, sharing one, restoring a real file of the Vue app, pull to refresh, the support links. Session 9: the all-reminders page, the contact and category forms, the contact picker, contact transfers in the statistics. Fix what comes back.

**The upstream rewrite changes Phase 4.** Wallet balances are now *derived*: `currentBalance = openingBalance + Σ transaction effects` (`client/src/modules/balance-ledger`). Port the new code; don't port from memory of 1.22.1.

1. **Phase 4 data layer: DONE in session 4.** The balance ledger, resource store, sync, wallet balance hooks and shared getters are in place (details in PROGRESS.md). The contact half of the balance hooks was added with Phase 10 (session 7).
2. **Phase 4 screens: DONE in session 4.** Details and the open hooks are in PROGRESS.md (Phase 4).
3. **Phase 5 (transactions core): DONE in session 5.** Its hooks are all set now (`checkForBudgetLimit` Phase 8; `refreshContacts`, `ResourceSheetHooks.sortedContacts` / `openAddContact` Phase 10). The filter-store getters (filteredTransactions, groupedTransactionsByDate, report, lastSalaryTransaction, …) come with Phase 7.
4. Session 6 (client sync to ef255972) was tested by the user: OK.
5. **The financial goals feature and Phases 6–8 (dashboard, transactions, budgets): written in session 6** (see PROGRESS.md); test them (`test/views/goals_test.dart`, `dashboard_test.dart`, `transactions_test.dart`, `budgets_test.dart`, then on a device: charts, export/share, the import file picker, budget drag/swipe). Then **Phases 9–15** (next: loans + installments + reminders/notifications, rewritten upstream in 1.25) as listed in `MIGRATION_PLAN.md` (dashboard → transactions view → budgets → loans + notifications → contacts/debts → notes/cheques/calendar → assets/rates → SMS (`BankSmsHooks`) → sync/backup → legacy importer + release). **1.25 rewrote loans (Phase 9: new loan form, installments month view, timeline, loan-detail page, per-loan reminders via a new `reminder` store / `reminders` IDB store / `reminder-scheduler`), notes (Phase 11: detail sheet, form sheet, per-note reminders), and the budget / assets / debts / contacts pages (shared headers, summary cards, sort modes with drag reorder).** Port those from the new source; PROGRESS.md "Phases 6–15" lists the files.

Also open:
- Split `index_db/simple_stores.dart` into one file per IDB file when each feature is ported, and add the "populated" helpers (`transactions.js` incl. `idbStoreTransactionWithResourceDelta`, `assets.js`, `budgets.js`, `checks.js`, `asset-transactions.js`).
- Base widgets still to port: number input/decimal, text area, tab, slider, carousel, tooltip, chart (fl_chart), other loading spinners.
- **Status-bar colour per page** (`usePageTopColor` / route `meta.color`) is not ported anywhere yet. Since 1.25 almost every page has `meta.color: '--palette-surface'` (the headers are surface-coloured), so the bars just follow the surface; use `AnnotatedRegion<SystemUiOverlayStyle>` where a page differs.
- **Logout and delete-data flows are untested.** A logged-in fixture now exists: `_boot(..., secure: {'token': _fakeJwt()})` in `app_smoke_test.dart`. Add tests with it, and check the flows on a device.
- **Check on a device:**
  - Biometric prompt on lock, verify sheet and toggle. Some devices pause the app during the prompt; `biometricPromptActive` should keep it from re-locking.
  - The initial sync overlay after a real login.
  - The bottom safe-area padding of sheets with 3-button navigation.
  - The keyboard over form sheets: the sheet route doesn't move for it. The note and check forms pad for it themselves (`sheetKeyboardInset` in `components/shared/form_fields.dart`); the older form sheets don't, so check that their lower fields stay reachable.
- The Phase 0 device spike of reading the legacy IndexedDB was never run: item 0 (b) above replaces it.

## 6. Machine and build notes (important)

- Always set the mirrors in the shell before Flutter commands:
  ```powershell
  $env:PUB_HOSTED_URL='https://pub.flutter-io.cn'; $env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'
  cd C:\poolato\flutter
  C:\flutter\bin\flutter.bat analyze --no-pub
  C:\flutter\bin\flutter.bat test --no-pub
  C:\flutter\bin\flutter.bat build apk --debug --no-pub --dart-define-from-file=env/zarinpal.env
  ```
  Run long builds in the background and redirect to a log. A rebuild takes 40 s to 3.5 min.
- **Installed in session 1:** Android SDK **platform 37.0** (`C:\Android\Sdk\platforms\android-37.0`, sha1 verified, `package.xml` written). `flutter_local_notifications` and `permission_handler` need compileSdk 37; without it Gradle hangs on dl.google.com.
- `android/app/build.gradle.kts`: `compileSdk = 37`, core library desugaring on.
- `android/build.gradle.kts`: the gvt1 redirector is added to `allprojects.repositories`. Project-level repositories override the user's `~/.gradle/init.d` script, so it is needed here too.
- **Removed packages:**
  - `flutter_inappwebview`: incompatible with AGP 9. The legacy IndexedDB reader will be native Kotlin: an `android.webkit.WebView` with `shouldInterceptRequest` on `https://localhost`, behind a MethodChannel.
  - `flutter_native_splash`: needs platform 31. The splash is set by hand in `res/drawable/launch_background.xml`, using the Capacitor icons and splash logo.
- **Manifest:** `singleTask`, `poolato://` deep-link filter, INTERNET, USE_BIOMETRIC, https VIEW query. Add the SMS, notification and storage permissions in their phases.
- `MainActivity` extends `FlutterFragmentActivity`; `LaunchTheme`/`NormalTheme` use `Theme.AppCompat.*` (+ `androidx.appcompat:appcompat:1.7.1` in `app/build.gradle.kts`).
- Don't commit mirror URLs in `pubspec.lock`. `c:\poolato\flutter` is now a git repo (branch `main`, set up by the user); commit only if the user asks. `c:\poolato\client` is a git repo too; use it to diff upstream pulls.
- The auto-mode classifier blocks commands that print `client/.env`. Never cat it.
- **No Python** on this machine; use node or the Edit tool for scripted edits. Inside `sed`, Windows backslash paths are easy to get wrong.

**Machine B (session 6):** `C:\Users\Server\Desktop\poolato` holds `client`, `wallet-flutter` (the Flutter project, its own git repo), `server` and others. No Flutter SDK, no `C:\flutter`; Android SDK at `C:\Android` with platforms 30/34/36 only (**no platform 37**, which the build needs, see above). Network: `storage.googleapis.com`, `pub.dev` and `github.com` were blocked (403 / no route), `storage.flutter-io.cn` unreachable, `pub.flutter-io.cn` and `dl.google.com` reachable. **The user asked not to try installing Flutter there.** Node 24 and Python 3.12 exist on machine B. Worktree files are CRLF (git autocrlf, LF in the index): scripted edits must keep CRLF; the session-6 `ed.js` helper did that (see section 7).

## 7. Helper scripts (in the session scratchpad; recreate if missing)

- `extract-icons.js <iconsDir> <outDir>`: copies the `<template>` SVG from each `.icon.vue` file (`face-10` has an odd `<template\n>` tag; handled manually).
- `js2dart.mjs <src.js> <out.dart>`: imports a data-only JS module and writes Dart `const` literals (with the `ignore_for_file: constant_identifier_names` header). Since session 3 it also inlines `@/…` imports of other data-only modules (e.g. default-categories → adjustment-categories). Write it with the Write tool, not a bash heredoc, which mangles backslashes. To run a Vue utility under node with a fixed "now", subclass `Date` globally (see session 3's `run2.mjs`: `class extends Date` whose no-arg constructor uses a fixed timestamp).
- `check-fa.js <client/src> <dart files…>` (session 2, recreated in session 6): every Persian fragment of every Dart string literal must occur in some `.vue`/`.js` file (whitespace-normalised). Run it on each new file to catch ZWNJ/spacing typos.
- `ed.js <edits.js>` (session 6): `edits.js` exports `[[file, search, replace], …]` with LF strings; every search must match exactly once or nothing is written; CRLF files stay CRLF. Write `edits.js` with the Write tool (JS template literals: escape `\${` and backticks).
- `brackets.js <dart files…>` (session 6): bracket balance that understands Dart strings and ${…} interpolation; a cheap syntax check when there is no SDK.
- Icons: since session 6 the extraction is a node one-liner over `git diff --name-only <old> HEAD -- src/components/common/icons/` (the `<template>` body → `assets/icons/<name>.svg`); check the result for Vue bindings (` :attr=`, `{{`).
- **Reference vectors from the real JS:** copy the Vue utility files into the scratchpad as `.mjs` files, add `.mjs` to their relative imports, and load jalaali-js with `createRequire('C:/poolato/client/package.json')('jalaali-js')`. Then run them under node and paste the outputs into Dart tests.
- Use node one-liners to pull exact strings out of `.vue` files (e.g. `premium_messages.dart`). **Never retype or guess Persian UI text**; copy it from source and verify with `check-fa.js`.

## 8. Porting conventions (keep consistent)

- Copy behaviour and quirks 1:1; note real bugs in `PROGRESS.md` instead of silently fixing them. Known ones:
  - the `notes` route title is "منابع مالی";
  - signup sends `name: ''`;
  - the confirmation modal's default cancel text is the typo "لفو";
  - the calendar opens on today's month when the value is in Farvardin (`month - 1 || …`); the date picker lost this quirk in its 1.24.6 redesign;
  - a critical update modal cannot be dismissed;
  - the profile page's Android back button closes without saving;
  - editing a default category's type clears that type's default (`setDefaults({ key })` without a value).
- JS truthiness: `x || 'fallback'` must treat `''` as missing (the default profile has `birthdate: ''`). Don't translate it as `??`.
- Text nodes in templates collapse whitespace; when a JS template literal has newlines and indentation, collapse runs of whitespace (`profile.dart` `_collapse`).
- Every Vue file gets a Dart file at the mirrored path, with a header comment `// Port of <vue path>`. When two Vue files are near-copies, share one widget and keep a thin file per Vue file; split them again when upstream changes only one (as happened to date-picker / calendar in 1.24.6).
- Use CSS values literally: colours via palette tokens, `space()`, radii, typography levels, and the same durations and curves.
- **Don't run `dart format` on existing files.** The code base isn't formatted with it, so it reflows whole files and buries the real change. Format only new files, if at all.
- **Safe area (since 1.24.7 the app is edge-to-edge):**
  - The main shell has `SafeArea(bottom: false)`, and the footer pads by the inset.
  - Sheets pad by `viewPadding.bottom` themselves.
  - Bare routes and the auth shell go through `_safeBottom`.
  - A new full-height screen outside those must pad its own bottom with `MediaQuery.paddingOf(context).bottom`, inside its background, where the Vue code has `var(--safe-area-bottom)`. Don't add the inset again inside a sheet or a padded route.
- **Tests:**
  - `app_smoke_test.dart` loads the real IranYekan font; the default test font overflows fixed-height boxes.
  - Tests ending on the main shell call `_drainToasts`.
  - Store tests mount a `ToastificationWrapper` and wrap DB calls in `tester.runAsync`.
  - The drift "database created multiple times" warning in the smoke tests is expected.
  - Screen tests (`test/views/`) mount the view alone in a `MaterialApp` with an in-memory DB; long lists are lazy, so use `scrollUntilVisible`.
- **Hooks for later phases** are static nullable functions on a `...Hooks` class next to the screen that needs them (`SettingsHooks`, `ExitAppHooks`, `ResourceFormHooks`, `ResourcesHooks`, `BankSmsHooks`). The screen works without them; the later phase sets them in `app.dart`.
- Each phase ends with `flutter analyze` (0 issues), `flutter test` (all pass), a debug APK build, and updates to `PROGRESS.md` and this file.

## 9. Last build

- 2026-12-28 (session 9): release APK OK (zarinpal env, 687 s, 85.1 MB, **debug-signed**: no key.properties). Output: `build/app/outputs/flutter-apk/app-release.apk`. Analyze clean, 277 tests pass. Don't start two `flutter test` runs at the same moment: they race on `build/unit_test_assets` and lock `sqlite3.dll`. Use one run with `-j 5`.
- 2026-12-27 (session 8, Phases 13–14): debug APK OK (zarinpal env), same output path. Analyze clean, 258 tests pass.
- 2026-12-27 (session 8, Phase 12): debug APK OK (zarinpal env), same output path. Analyze clean, 179 tests pass.
- 2026-12-27 (session 8, Phase 11): debug APK OK (zarinpal env), same output path. Analyze clean, 165 tests pass.
- 2026-12-27 (session 8): debug APK OK (zarinpal env). Output: `build/app/outputs/flutter-apk/app-debug.apk`. Analyze clean, 150 tests pass. This machine has 8 GB of RAM: don't run the tests while Gradle runs, and stop its daemon after a build.

- 2026-12-23 (session 6, machine B): no SDK here; **the user tested the result on their side: OK**. check-fa clean on the new files. The commands, for a machine with Flutter:
  ```powershell
  flutter pub get; flutter analyze --no-pub; flutter test --no-pub; flutter build apk --debug --no-pub --dart-define-from-file=env/zarinpal.env
  ```
  (`env/` was empty on machine B: the env files are gitignored; copy them over.)

- 2026-12-16 (session 5): Phase 5 debug APK OK (43 s). Output: `build/app/outputs/flutter-apk/app-debug.apk`. Analyze clean, 104 tests pass.
- 2026-12-16 (session 4): Phase 4 debug APK OK (117 s). Output: `build/app/outputs/flutter-apk/app-debug.apk`. Analyze clean, 87 tests pass.
- 2026-11-16 (session 2): Phase 3 debug APK OK (214 s), then rebuilt with the category store: OK (41 s incremental). Output: `build/app/outputs/flutter-apk/app-debug.apk`.
- 2026-11-16 (session 3): **no APK built after the client-pull changes** (the user asked not to build). A build was started and stopped while Gradle was still downloading the new dependencies (local_auth_android → androidx.biometric/fragment, androidx.appcompat 1.7.1 and its tree). It was slow, not broken: the gvt1 redirector takes ~5 s per request, and Gradle tries it first even for Maven Central artifacts. Dart side: analyze clean, 42 tests pass. Expect the first build after this to take long. If it crawls, restrict the gvt1 repo in `android/build.gradle.kts` to Google groups (`content { includeGroupByRegex("androidx.*"); includeGroupByRegex("com\\.android.*"); includeGroupByRegex("com\\.google.*") }`).
