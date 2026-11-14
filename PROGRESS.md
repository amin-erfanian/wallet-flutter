# Migration progress log

Read `MIGRATION_PLAN.md` first. Then continue from the first unchecked item below.
Rules: never modify `c:\poolato\client`. Build an APK at the end of every phase. Update this file after every step.

## How to build / test (Windows, mirrors)
```powershell
$env:PUB_HOSTED_URL='https://pub.flutter-io.cn'; $env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'
cd C:\poolato\client-flutter
C:\flutter\bin\flutter.bat test --dart-define=BACKUP_SECRET=x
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
- [x] tests: 15 passing (+ set passcode flow)
- (older note) tests: 14 passing (cipher, converters, db codec + in-memory DB, app boot: intro flow → signup, passcode lock wrong/right, main shell, PREMIUM_PURCHASE paywall)
- Gradle: `android/build.gradle.kts` allprojects repositories now include the gvt1 redirector first (project-level repos override the init.d settings repos; without it `androidx.core:1.18.0` was not found)
- [ ] base kit remaining: base-text-input(-new), base-number-input, base-number-decimal, base-password-input, base-text-area, base-select, base-tab, base-slider, base-carousel, base-tooltip, base-chart (fl_chart), action-bottom-sheet, alter-bottom-action, options (popup), confirmation-modal, loading spinners, date-picker/calendar/time-picker (Phase 11/2)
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
- [ ] profile view port (needs base-select, date-picker (Jalali), reset-data-otp sheet, logout/delete-data flows)
- [x] `utilities/is_premium_user_utilities.dart` (RS256 verify sub/aud/uid, remaining days)
- [x] `services/payment_service.dart` (provider from env), `views/tools/premium/premium.dart` + `premium_content.dart` (plans, discount, monthly price, features, buy → external browser; guest → login), `constants/premium_messages.dart` (generated)
- [x] paywall = sheet route `premium-purchase` (full, title پولاتو پلاس, `?messageTitle=`); App subscribes to `PREMIUM_PURCHASE` and pushes it (tested)
- [x] `views/payment/payment_result_view.dart` (success refreshes premium token / failed)
- [x] deep links `poolato://<route>` via app_links (launch + running) in app.dart
- [x] main layout bootstrap: premium token refresh (logged in), `premium-gift` sheet once (`seenGiftModal`), `signup-premium` sheet 1s after signup (`showSignupGiftModal`) (`components/general/premium_gift_modal.dart`)
- [ ] main layout: update modal (app-info), auto sync on open/resume, pull-to-refresh, filter sync with resources/categories (with Phases 4/14)
- [x] passcode settings page `/tools/passcode` + sheet route `set-passcode` (choose/confirm slides) (tested end to end)
- [ ] Phase 3 APK build (current code builds; mark done when profile + update modal are in)

## Android project
- applicationId/namespace `ir.poolato_co.app.twa`, launchMode singleTask, `poolato://` deep link filter, INTERNET permission, https VIEW query (url_launcher)
- Launcher icons + splash (white + 200dp splash_logo) + `ic_stat_notification` copied from the Capacitor project
- `flutter_native_splash` REMOVED (its Android module needs platform 31; the splash is set by hand in launch_background.xml instead)

## Phases 4–15
Not started. See MIGRATION_PLAN.md.

## Notes / decisions taken during work
- Number display: the Vue app prints Latin digits with commas (formatNumberWithCommas) and the IranYekan font draws them; same here.
- DB rows are Maps (like the JS objects) so store logic ports 1:1; columns exist per field for querying.
- Dart constant names kept from JS (e.g. `BANKS`, `TOOLS_TILES`); `icons.dart` exports `categories/faces/profile/tools` and `palette.dart` exports `colors`, so import them with a prefix when names clash.
