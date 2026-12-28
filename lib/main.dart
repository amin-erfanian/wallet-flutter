// Port of main.js: create the app and register plugins.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'index_db/database_provider.dart';
import 'modules/legacy_import/legacy_import.dart';
import 'modules/storage_manager/local_storage.dart';
import 'utilities/error_reporter.dart';
import 'views/legacy_import_view.dart';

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

    void startApp() {
      final container = ProviderContainer();
      runApp(UncontrolledProviderScope(container: container, child: PoolatoApp(container: container)));
    }

    // the first launch after the update from the Vue version: its data moves
    // here before any store loads
    const legacyImport = LegacyImport();
    bool isImportNeeded;
    try {
      isImportNeeded = await legacyImport.isNeeded();
    } catch (error, stack) {
      // starting without knowing could put new data next to the old one
      reportError(error, stackTrace: stack, context: {'where': 'legacy import check'});
      isImportNeeded = true;
    }
    if (!isImportNeeded) return startApp();
    runApp(LegacyImportApp(
      onImport: () async {
        if (await legacyImport.isNeeded()) {
          await legacyImport.run(database: dbPromise, storage: LocalStorage.instance);
        }
      },
      onSkip: legacyImport.skip,
      onDone: startApp,
    ));
  }, (error, stack) => reportError(error, stackTrace: stack, source: 'zone'));
}
