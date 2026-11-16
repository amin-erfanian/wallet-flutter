// Port of router/index.js: createRouter + guards.
import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../libs/http.dart';
import '../stores/application/application_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../utilities/error_reporter.dart';
import '../views/not_found_view.dart';
import 'config/guards.dart';
import 'config/routes.dart';
import 'config/views.dart';

GoRouter createRouter(ProviderContainer container) {
  registerViews();

  // Re-run the guards when login / intro / passcode / lock state changes.
  final refresh = ValueNotifier<int>(0);
  void refreshAfterFrame() {
    SchedulerBinding.instance.addPostFrameCallback((_) => Future.microtask(() => refresh.value++));
    SchedulerBinding.instance.ensureVisualUpdate();
  }
  container.listen(userProvider, (prev, next) {
    if (prev?.hasSeenIntro != next.hasSeenIntro ||
        prev?.passcode != next.passcode ||
        prev?.isLoggedIn != next.isLoggedIn) {
      // Deferred until the router has reported its route information for
      // the next frame: these changes often follow a sheet's pop (e.g. the
      // verify-passcode sheet, then passcode = null), and refreshing in the
      // same tick re-parses the stale stack and brings the sheet back.
      refreshAfterFrame();
    }
  });
  // Locking refreshes at once: it must apply even while backgrounded (no
  // frames drawn). Unlocking can follow a sheet's pop, so it is deferred too.
  container.listen(applicationProvider.select((s) => s.isAppUnlocked), (_, unlocked) {
    if (unlocked) {
      refreshAfterFrame();
    } else {
      refresh.value++;
    }
  });

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refresh,
    routes: buildRoutes(),
    redirect: (context, state) => beforeEach(container, state),
    errorBuilder: (context, state) => const NotFoundView(),
  );

  router.routerDelegate.addListener(() {
    currentRouteForReports = router.routerDelegate.currentConfiguration.uri.toString();
  });

  // http.js: a 401 replaces the route with /login
  HttpService.onUnauthorized = () => router.go('/login');
  return router;
}
