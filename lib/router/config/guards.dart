// Port of router/config/guards.js (beforeEach) as a go_router redirect.
// The passcode lock is ON (decision 2026-11-11): with a passcode set and the
// app locked, every route goes to /lock?redirectPath=<original>.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../modules/storage_manager/local_storage.dart';
import '../../stores/application/application_notifier.dart';
import '../../stores/user/user_notifier.dart';
import 'route_names.dart';

const _authRoutes = [RouteNames.login, 'signup'];

String? beforeEach(ProviderContainer container, GoRouterState state) {
  final user = container.read(userProvider);
  final app = container.read(applicationProvider);
  final name = state.topRoute?.name;
  final path = state.uri.path;

  if (!user.hasSeenIntro && path != '/intro') return '/intro';

  final hasToken = LocalStorage.isValidToken(localStorage.getItem('token'));
  if (!hasToken &&
      ![RouteNames.signupConfirm, RouteNames.resetPassword].contains(name) &&
      (user.isLoggedIn || (user.data['id'] as String? ?? '').isNotEmpty)) {
    // Deferred: a redirect must not modify providers synchronously.
    Future.microtask(() => container.read(userProvider.notifier).resetLoginData());
  }

  if (hasToken && _authRoutes.contains(name)) return '/';

  final passcode = user.passcode;
  final locked = passcode != null && passcode.isNotEmpty && !app.isAppUnlocked;
  if (locked && name != RouteNames.lock) {
    return Uri(path: '/lock', queryParameters: {'redirectPath': state.uri.toString()}).toString();
  }
  if (!locked && name == RouteNames.lock) return '/';

  return null;
}
