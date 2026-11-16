// Replacement for `window.location.reload()` in the Vue app.
// A reload re-created every Pinia store from localStorage / IndexedDB and
// re-ran the router guards. Here: rebuild the persisted stores, ask every
// registered feature store to reload its data, then navigate so the guards
// run again (e.g. after logout → intro, since localStorage was cleared).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../stores/application/application_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../sync_service/sync_service.dart';

void reloadApp(WidgetRef ref, GoRouter router, {String location = '/'}) {
  ref.invalidate(userProvider);
  ref.invalidate(applicationProvider);
  reloadAppData();
  router.go(location);
}
