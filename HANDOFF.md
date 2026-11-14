# Poolato Flutter migration: session handoff

> **To the next Claude session:** read this file first, then `MIGRATION_PLAN.md` (full plan + inventories) and `PROGRESS.md` (detailed checklist). Continue from "Next steps" below. Update this file and `PROGRESS.md` at the end of every work session.

Last updated: 2026-11-11 (session 1)

---

## 1. What the project is

- **Source app (read-only, never modify):** `c:\poolato\client`, Vue 3 + Pinia + IndexedDB + Capacitor 8, v1.22.1 (versionCode 58). Persian RTL personal-finance app "Poolato".
- **Server (read-only reference):** `c:\poolato\server` (Express + Mongoose). Models in `server/models`, routes in `server/routes`.
- **Target:** `c:\poolato\client-flutter`, Flutter Android app, Dart package `poolato`.
- The user sends commands from `c:\poolato`. The user's global CLAUDE.md describes blocked networks and mirrors (see section 6).

## 2. Decisions the user approved (do not re-ask)

| Topic | Decision |
|---|---|
| Palettes | Keep the 6 palettes (spring, coral, ocean, lavender, sunset, berry) × light/dark/system. **Spring is the default.** `#42b883` is not used anywhere. |
| Passcode lock | **ON** (it was commented out in the Vue guard). Re-locks when the app goes to background. |
| Modals, action sheets, option menus | Imperative routes (`showBaseModal`, `showActionBottomSheet`, popup). **Custom pages and bottom sheets are named go_router routes.** |
| Folder | `c:\poolato\client-flutter` |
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
- **Transitions:** `lib/router/transitions.dart`:
  - `FadeTransitionPage`: 0.2s, used for all routes;
  - `SlidePage`: 0.4s, or 0.3s for dashboard pages, `Cubic(.54,.35,.29,.99)`, enters from the right;
  - `SlideUpPage`: 0.3s;
  - `BottomSheetPage`, which uses `PoolatoSheetRoute` in `components/common/base/base_bottom_sheet.dart`: sizes content / full / percent, the Vue drag thresholds, `showPoolatoSheet` for imperative use.
- **Guards:** `lib/router/config/guards.dart`: intro, auth routes, passcode lock with `redirectPath`.
- **Theme:** `lib/theme/`: every `--palette-*` token is in `palette_tokens.dart`; use `context.palette.primary` or `context.palette['token-name']`. `typography.dart` has every `typography()` level, `space(n)` = 4n px, and `Radii`.
- **DB:** `lib/index_db/index_db.dart`.
  - 16 tables from `TableSpec`s: same stores and keys as walletDB v13.
  - Each table has real columns plus an `extras` JSON column, and a lossless Map⇄row codec. Records stay Maps, like the JS objects, so store logic ports 1:1.
  - No drift codegen: the tables are created in the `onCreate` hook.
  - `dbPromise` global is in `database_provider.dart`; tests swap it with `setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()))`.
  - The DAO functions keep the IDB names (`idbGetResources`, …) in `simple_stores.dart`.
- **localStorage:** `lib/modules/storage_manager/local_storage.dart`: synchronous `localStorage.getItem/setItem/removeItem`, same key names as Vue.
- **HTTP:** `lib/libs/http.dart` (dio): same headers, unwrapping and 401 handling; throws `HttpError`.
- **Constants:** `lib/constants/*` were GENERATED from the JS files with `js2dart.mjs` (section 7). Do not hand-edit; regenerate instead.
- **Icons:** `assets/icons/**.svg` (298, extracted from the `.icon.vue` files) + `BaseIcon('name', path: '/banks', size:, color:)`. `currentColor` follows `color`.
- **Event bus:** `lib/modules/event_bus/event_bus.dart`, same API. `PREMIUM_PURCHASE` makes the app push the `premium-purchase` sheet route.
- **Sync:** `lib/sync_service/sync_service.dart` is the orchestrator. Each feature registers its entity sync in `SyncRegistry.group1/2/3` and its store reload in `reloads`.
- **Settings page:** some items are wired through `SettingsHooks` (in `views/tools/settings/settings.dart`). Fill those in when the related feature is ported.

## 4. Done so far (session 1)

**Phase 0 (spikes):**
- [x] Project created, appId `ir.poolato_co.app.twa`, version `1.22.1+59`.
- [x] All dependencies resolved through the mirror.
- [x] Debug APK builds with every native plugin.
- [ ] Device spikes, still open (need a phone with the 1.22.1 app): reading the legacy IndexedDB, and headless Dart SMS parsing.

**Phase 1 (foundation): DONE, APK builds.**
- Theme, fonts, icons, constants, env config.
- Cipher: CryptoJS-compatible AES, tested against a real crypto-js vector.
- DB layer + tests, `localStorage`, HTTP, error reporter, toast.
- Router + guards + layouts (main shell with footer and double-back-to-exit, auth layout), `main.dart` / `app.dart`.
- Base widgets: icon, bottom_sheet, modal, button, return_header, toggle, skeleton, checkbox/radio, expansion, sheet_header, text/password input; action sheets (`showActionBottomSheet`, `showAlterBottomAction`), `showConfirmationModal`, otp, numpad, profile_avatar.

**Phase 2 (intro, user store, settings): mostly done, APK builds.**
- User store with the same persisted `user` JSON blob, application store.
- Intro: welcome and theme steps. The currency, wallet and reminder steps are **placeholders**.
- Palette page, settings page (pickers and reminders still need wiring).

**Phase 3 (auth, profile, premium, passcode): mostly done.**
- Login, signup, OTP confirm, forget/reset/change password.
- Lock screen; `/tools/passcode` + `set-passcode` sheet.
- Tools hub. The `profile` route exists, but the profile **screen is a placeholder**.
- `isPremiumUser` (RS256), payment service, premium page, `premium-purchase` paywall sheet, payment success/failed, `poolato://` deep links.
- Premium token refresh + gift / signup-gift sheets in the main layout.

**Tests:** 15 passing (`flutter test`): cipher, converters, DB, intro flow, lock wrong/right, main shell, paywall, set passcode.

## 5. Next steps, in order

1. **Jalali date picker + calendar + time picker.** Ports of `components/general/date-picker.vue`, `calendar.vue`, `components/common/time-picker.vue`, `custom-picker.vue`; use `shamsi_date`. Also port `utilities/jalaali-calculations.js`, `getFormattedDate.js`, `period-context-manager.js`, `get-period-type-filter-range.js`.
2. **Profile page** (`components/view-component/tools/profile/profile.vue`):
   - name, gender (needs `base-select`), birthdate (date picker);
   - submit changes (`updateProfile`);
   - logout: wipe DB + `localStorage`, with an optional "sync then logout";
   - delete data via the `reset-data-otp` sheet.
   - Register it in `views.dart` under `RouteNames.profile`.
3. **App-update popup** (`components/general/update-modal.vue`, uses `applicationProvider.hasUpdate`). Then mark the Phase 3 APK build done.
4. **Phase 4: wallets, categories, currency selection.**
   - **Stores and data:**
     - `stores/resource` (409 lines) and `stores/category` as Riverpod notifiers;
     - `stores/shared` getters (defaultResource / defaultExpenseCategory / defaultIncomeCategory);
     - `services/resource.service.js`, `services/category.service.js`;
     - `sync-service/resources.js`, `sync-service/categories.js`, registered in `SyncRegistry`.
   - **Wallet screens:**
     - views: `views/add-resource/*` (sheets `add-resource-type`, `add-bank-resource`, `add-non-bank-resource`), `views/tools/resources/resources.vue`, `currencies-breakdown`, the `titled-transactions` custom page;
     - components: `components/general/bank-selection.vue`, `components/view-component/tools/resources/*` (`transfer` can wait for Phase 5).
   - **Category screens:** `views/tools/category/category-list.vue` and `components/view-component/tools/categories/*`.
   - **Shared sheets and pickers:**
     - `components/shared/currencies-bottom-sheet.component.vue` and `icon-palette-bottom-sheet`;
     - `constants/banks` + `utilities/bank-logo.utilities.js` + `composables/useMainCurrency`.
   - **Fill in placeholders:** intro steps `main_currency.dart` and `resource.dart`; the settings currency, wallet and category pickers (`SettingsHooks`).
   - **Finally:** add tests and build the APK.
5. Phases 5–15 are as listed in `MIGRATION_PLAN.md` (transactions core → dashboard → transactions view → budgets → loans + notifications → contacts/debts → notes/cheques/calendar → assets/rates → SMS → sync/backup → legacy importer + release).

Also open:
- Split `index_db/simple_stores.dart` into one file per IDB file when each feature is ported, and add the "populated" helpers (`transactions.js` incl. `idbStoreTransactionWithResourceDelta`, `assets.js`, `budgets.js`, `checks.js`, `asset-transactions.js`).
- Base widgets still to port: number input/decimal, select, tab, slider, carousel, tooltip, chart (fl_chart), text area, loading spinners, options popup.

## 6. Machine and build notes (important)

- Always set the mirrors in the shell before Flutter commands:
  ```powershell
  $env:PUB_HOSTED_URL='https://pub.flutter-io.cn'; $env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'
  cd C:\poolato\client-flutter
  C:\flutter\bin\flutter.bat analyze --no-pub
  C:\flutter\bin\flutter.bat test --no-pub
  C:\flutter\bin\flutter.bat build apk --debug --dart-define-from-file=env/zarinpal.env
  ```
  Run long builds in the background and redirect to a log. A rebuild takes ~2–3 min; the first build took ~20 min.
- **Installed in session 1:** Android SDK **platform 37.0** (`C:\Android\Sdk\platforms\android-37.0`, sha1 verified, `package.xml` written). `flutter_local_notifications` and `permission_handler` need compileSdk 37; without it Gradle hangs on dl.google.com.
- `android/app/build.gradle.kts`: `compileSdk = 37`, core library desugaring on.
- `android/build.gradle.kts`: the gvt1 redirector is added to `allprojects.repositories`. Project-level repositories override the user's `~/.gradle/init.d` script, so it is needed here too.
- **Removed packages:**
  - `flutter_inappwebview`: incompatible with AGP 9. The legacy IndexedDB reader will be native Kotlin: an `android.webkit.WebView` with `shouldInterceptRequest` on `https://localhost`, behind a MethodChannel.
  - `flutter_native_splash`: needs platform 31. The splash is set by hand in `res/drawable/launch_background.xml`, using the Capacitor icons and splash logo.
- **Manifest:** `singleTask`, `poolato://` deep-link filter, INTERNET, https VIEW query. Add the SMS, notification and storage permissions in their phases.
- Don't commit mirror URLs in `pubspec.lock`. The project is not a git repo yet; commit only if the user asks.
- The auto-mode classifier blocks commands that print `client/.env`. Never cat it.

## 7. Helper scripts (in the session scratchpad; recreate if missing)

- `extract-icons.js <iconsDir> <outDir>`: copies the `<template>` SVG from each `.icon.vue` file (`face-10` has an odd `<template\n>` tag; handled manually).
- `js2dart.mjs <src.js> <out.dart>`: imports a data-only JS module and writes Dart `const` literals. Write it with the Write tool, not a bash heredoc, which mangles backslashes.
- Use node one-liners to pull exact strings out of `.vue` files (e.g. `premium_messages.dart`). **Never retype or guess Persian UI text**; copy it from source.

## 8. Porting conventions (keep consistent)

- Copy behaviour and quirks 1:1; note real bugs in `PROGRESS.md` instead of silently fixing them. Known ones:
  - the `notes` route title is "منابع مالی";
  - signup sends `name: ''`;
  - the confirmation modal's default cancel text is the typo "لفو".
- Every Vue file gets a Dart file at the mirrored path, with a header comment `// Port of <vue path>`.
- Use CSS values literally: colours via palette tokens, `space()`, radii, typography levels, and the same durations and curves.
- Each phase ends with `flutter analyze` (0 issues), `flutter test` (all pass), a debug APK build, and updates to `PROGRESS.md` and this file.
