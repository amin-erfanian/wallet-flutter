// Port of main.js: create the app and register plugins.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'modules/storage_manager/local_storage.dart';
import 'utilities/error_reporter.dart';

// the background SMS receiver's entry point, kept in the build by this export
export 'utilities/sms_extracter/native_entry.dart' show smsExtractorMain;

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await LocalStorage.init();
    // main.js initSafeArea / SafeAreaPlugin.java: the app is edge-to-edge,
    // drawn under the status bar and the navigation bar (Android 15+ forces
    // it anyway); screens pad themselves by MediaQuery's insets
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      reportError(details.exception, stackTrace: details.stack, source: 'flutter');
    };

    final container = ProviderContainer();
    runApp(UncontrolledProviderScope(container: container, child: PoolatoApp(container: container)));
  }, (error, stack) => reportError(error, stackTrace: stack, source: 'zone'));
}
