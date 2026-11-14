// Port of router/index.js: createRouter + guards.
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
  container.listen(userProvider, (prev, next) {
    if (prev?.hasSeenIntro != next.hasSeenIntro ||
        prev?.passcode != next.passcode ||
        prev?.isLoggedIn != next.isLoggedIn) {
      refresh.value++;
    }
  });
  container.listen(applicationProvider.select((s) => s.isAppUnlocked), (_, _) => refresh.value++);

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
