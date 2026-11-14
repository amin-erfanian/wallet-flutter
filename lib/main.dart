// Port of main.js: create the app and register plugins.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'modules/storage_manager/local_storage.dart';
import 'utilities/error_reporter.dart';

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await LocalStorage.init();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      reportError(details.exception, stackTrace: details.stack, source: 'flutter');
    };

    final container = ProviderContainer();
    runApp(UncontrolledProviderScope(container: container, child: PoolatoApp(container: container)));
  }, (error, stack) => reportError(error, stackTrace: stack, source: 'zone'));
}
