// Port of router/config/routes.js: same names, paths, titles and layouts.
// Screens are swapped from ComingSoonView to the real views phase by phase.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../layout/auth_layout.dart';
import '../../layout/main_layout.dart';
import '../../layout/page_layout.dart';
import '../../theme/poolato_colors.dart';
import '../../views/coming_soon_view.dart';
import '../transitions.dart';
import 'route_names.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final GlobalKey<NavigatorState> _mainShellKey = GlobalKey<NavigatorState>(debugLabel: 'main');
final GlobalKey<NavigatorState> _authShellKey = GlobalKey<NavigatorState>(debugLabel: 'auth');

/// meta.title of every route (used by placeholders and for the window title).
const Map<String, String> routeTitles = {
  RouteNames.login: 'ورود',
  RouteNames.signupView: 'ثبت نام',
  RouteNames.signupConfirm: 'احراز هویت',
  RouteNames.forgetPasswordView: 'فراموشی کلمه عبور',
  RouteNames.resetPassword: 'تنظیم مجدد کلمه عبور',
  RouteNames.dashboard: 'داشبورد',
  RouteNames.dashboardSettings: 'تنظیمات داشبورد',
  RouteNames.quickAccessSettings: 'تنظیمات دسترسی سریع',
  RouteNames.transactions: 'تراکنش‌ها',
  RouteNames.transactionsCategory: 'تراکنش‌های دسته‌بندی',
  RouteNames.txMessagesList: 'پیامک‌های بانکی',
  RouteNames.budget: 'بودجه‌بندی',
  RouteNames.budgetDetail: 'بودجه‌بندی',
  RouteNames.due: 'رویدادها',
  RouteNames.tools: 'ابزارها',
  RouteNames.account: 'حساب کاربری',
  RouteNames.editProfile: 'ویرایش پروفایل',
  RouteNames.changePassword: 'تغییر رمز عبور',
  RouteNames.premium: 'خرید اکانت ویژه',
  RouteNames.txMessages: 'تنظیم پیامک‌های بانکی',
  RouteNames.categories: 'دسته‌بندی‌ها',
  RouteNames.settings: 'تنظیمات',
  RouteNames.reminders: 'همه یادآورها',
  RouteNames.sync: 'همگام‌سازی',
  RouteNames.local: 'پشتیبان‌گیری محلی',
  RouteNames.cloud: 'پشتیبان‌گیری ابری',
  RouteNames.palette: 'زمینه',
  RouteNames.resources: 'منابع مالی',
  RouteNames.resourceDetail: 'منابع مالی',
  RouteNames.creditWalletDetail: 'کیف اعتباری',
  RouteNames.notes: 'منابع مالی', // same (wrong) title as routes.js
  RouteNames.loan: 'اقساط',
  RouteNames.loanDetail: 'جزئیات تسهیلات',
  RouteNames.importTx: 'بازیابی تراکنش',
  RouteNames.support: 'پشتیبانی',
  RouteNames.assets: 'دارایی‌ها',
  RouteNames.assetDetail: 'دارایی‌ها',
  RouteNames.currency: 'نرخ ارز',
  RouteNames.contacts: 'مخاطبین',
  RouteNames.debt: 'بدهی و طلب',
  RouteNames.debtContact: 'بدهی و طلب',
  RouteNames.guides: 'آموزش ها',
  RouteNames.passcode: 'رمز ورود',
  RouteNames.check: 'چک و سفته',
  RouteNames.checkDetail: 'جزئیات چک',
  RouteNames.lock: 'رمز ورود',
  RouteNames.intro: 'خوش آمدید',
  RouteNames.paymentSuccess: 'پرداخت موفق',
  RouteNames.paymentFailed: 'پرداخت ناموفق',
  RouteNames.goals: 'اهداف مالی',
  RouteNames.goalDetails: 'هدف مالی',
};

/// `meta.footer`: the pages the floating footer shows on.
const Set<String> footerRoutes = {
  RouteNames.dashboard,
  RouteNames.transactions,
  RouteNames.due,
  RouteNames.tools,
};

/// `padding-bottom: var(--safe-area-bottom)` of the full-height screens.
Widget _safeBottom(Widget child) =>
    SafeArea(top: false, left: false, right: false, child: child);

/// Real views registered by each phase; anything missing shows ComingSoonView.
final Map<String, Widget Function(GoRouterState state)> viewBuilders = {};

Widget _view(String name, GoRouterState state) =>
    viewBuilders[name]?.call(state) ?? ComingSoonView(title: routeTitles[name]);

/// App.vue: every route change fades (0.2s).
GoRoute _route(String path, String name, {List<RouteBase> routes = const []}) => GoRoute(
      path: path,
      name: name,
      routes: routes,
      pageBuilder: (context, state) => FadeTransitionPage(
        key: state.pageKey,
        name: name,
        // per page, so the one being left stays in place while the footer moves
        child: PageBottomSpace(hasFooter: footerRoutes.contains(name), child: _view(name, state)),
      ),
    );

/// Custom pages (were `<transition>` + currentPage blocks): slide or slide-up
/// over the page that opened them, inside the same shell. The next ones come
/// with Phase 6 (notifications, widget-settings, titled-transactions).
// ignore: unused_element
GoRoute _customPage(String path, String name, {bool slideUp = false, int durationMs = 400}) => GoRoute(
      path: path,
      name: name,
      pageBuilder: (context, state) {
        final child = _view(name, state);
        return slideUp
            ? SlideUpPage(key: state.pageKey, name: name, child: child)
            : SlidePage(key: state.pageKey, name: name, durationMs: durationMs, child: child);
      },
    );

/// A plain screen without layout (scaffolded so it paints its own background).
GoRoute _bareRoute(String path, String name) => GoRoute(
      path: path,
      name: name,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => FadeTransitionPage(
        key: state.pageKey,
        name: name,
        // lock, intro and payment views: padding-bottom: var(--safe-area-bottom)
        // keeps the content above the navigation bar; the surface fills behind it
        child: Scaffold(body: _safeBottom(_view(name, state))),
      ),
    );

/// Bottom sheet routes, opened above the current screen with context.pushNamed.
final Map<String, BottomSheetPage<dynamic> Function(GoRouterState state)> sheetBuilders = {};

GoRoute _sheetRoute(String path, String name, {SheetSize size = const SheetSize.content(), String? title}) => GoRoute(
      path: path,
      name: name,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) =>
          sheetBuilders[name]?.call(state) ??
          BottomSheetPage(
            key: state.pageKey,
            name: name,
            size: size,
            title: title,
            child: ComingSoonView(title: title),
          ),
    );

List<RouteBase> buildRoutes() => [
      ShellRoute(
        navigatorKey: _authShellKey,
        // auth.layout.vue pads its bottom by the navigation bar; its
        // surface-container background fills behind it
        builder: (context, state, child) => Scaffold(
          backgroundColor: context.palette.surfaceContainer,
          body: _safeBottom(AuthLayout(child: child)),
        ),
        routes: [
          _route('/login', RouteNames.login),
          _route('/signup', RouteNames.signupView, routes: [
            _route('confirm', RouteNames.signupConfirm),
          ]),
          _route('/forget-password', RouteNames.forgetPasswordView, routes: [
            _route('reset', RouteNames.resetPassword),
          ]),
        ],
      ),
      ShellRoute(
        navigatorKey: _mainShellKey,
        builder: (context, state, child) => Scaffold(body: SafeArea(bottom: false, child: MainLayout(child: child))),
        routes: [
          _route('/', RouteNames.dashboard, routes: [
            _route('dashboard-settings', RouteNames.dashboardSettings),
            // each widget's own settings page, e.g. /widget-settings/quick-access
            _route('widget-settings/quick-access', RouteNames.quickAccessSettings),
          ]),
          _route('/transactions', RouteNames.transactions, routes: [
            _route('category/:id', RouteNames.transactionsCategory),
          ]),
          _route('/tx-messages-list', RouteNames.txMessagesList),
          _route('/budget', RouteNames.budget, routes: [
            _route(':id', RouteNames.budgetDetail),
          ]),
          _route('/due', RouteNames.due),
          _route('/tools', RouteNames.tools, routes: [
            for (final name in [
              RouteNames.premium,
              RouteNames.categories,
              RouteNames.settings,
              RouteNames.reminders,
              RouteNames.sync,
              RouteNames.local,
              RouteNames.cloud,
              RouteNames.palette,
              RouteNames.notes,
              RouteNames.importTx,
              RouteNames.support,
              RouteNames.currency,
              RouteNames.contacts,
              RouteNames.guides,
              RouteNames.passcode,
            ])
              _route(name, name),
            _route('resources', RouteNames.resources, routes: [
              _route(':id', RouteNames.resourceDetail),
              _route('credit/:id', RouteNames.creditWalletDetail),
            ]),
            _route('assets', RouteNames.assets, routes: [
              _route(':key', RouteNames.assetDetail),
            ]),
            _route('debt', RouteNames.debt, routes: [
              _route(':id', RouteNames.debtContact),
            ]),
            _route('check', RouteNames.check, routes: [
              _route(':id', RouteNames.checkDetail),
            ]),
            _route('goals', RouteNames.goals, routes: [
              _route(':id', RouteNames.goalDetails),
            ]),
            _route('loan', RouteNames.loan, routes: [
              _route(':id', RouteNames.loanDetail),
            ]),
            // 1.25: the account pages replace the profile panel of tools-view
            // (account/edit and account/password in routes.js)
            _route('account', RouteNames.account, routes: [
              _route('edit', RouteNames.editProfile),
              _route('password', RouteNames.changePassword),
            ]),
          ]),
          // routes.js declares it under /tools with an absolute path
          _route('/tx-messages', RouteNames.txMessages),
        ],
      ),
      _bareRoute('/lock', RouteNames.lock),
      _bareRoute('/intro', RouteNames.intro),
      _bareRoute('/payment-success', RouteNames.paymentSuccess),
      _bareRoute('/payment-failed', RouteNames.paymentFailed),

      // ---- bottom sheets (were v-model components) ----
      _sheetRoute('/add-transaction', RouteNames.addTransaction, size: const SheetSize.full()),
      _sheetRoute('/premium-purchase', RouteNames.premiumPurchase, size: const SheetSize.full(), title: 'پولاتو پلاس'),
      _sheetRoute('/set-passcode', RouteNames.setPasscode, size: const SheetSize.full(), title: ' '),
      _sheetRoute('/premium-gift', RouteNames.premiumGift),
      _sheetRoute('/signup-premium', RouteNames.signupPremium),
      _sheetRoute('/reset-data-otp', RouteNames.resetDataOtp),
      _sheetRoute('/verify-passcode', RouteNames.verifyPasscode, size: const SheetSize.full(), title: ' '),
    ];
