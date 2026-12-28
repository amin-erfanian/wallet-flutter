// Not a port: moves the data of the Capacitor (Vue) version of this app into
// this one, once, on the first launch after the update. LegacyImportPlugin.kt
// writes the old IndexedDB and localStorage to a file; here it goes into the
// database (all of it or nothing) and the preferences, before any store loads.
// The store, field and localStorage names are the same in both, so nothing is
// converted. The old data stays where it was, until the user deletes theirs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../index_db/index_db.dart';
import '../storage_manager/local_storage.dart';

/// Why an import failed, without any of the user's data in it (a
/// FormatException would quote the file).
class LegacyImportException implements Exception {
  const LegacyImportException(this.stage, this.reason);
  final String stage;
  final String reason;

  @override
  String toString() => 'LegacyImportException: $stage ($reason)';
}

class LegacyImport {
  const LegacyImport();

  static const _channel = MethodChannel('poolato/legacy_import');

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Is there data of the old version that wasn't moved (or skipped) yet?
  Future<bool> isNeeded() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isNeeded') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Moves everything. May be called again after an error: until it is done,
  /// nothing was added to the database by the user.
  Future<void> run({required PoolatoDatabase database, required LocalStorage storage}) async {
    final String path;
    try {
      path = (await _channel.invokeMethod<String>('export'))!;
    } on PlatformException catch (error) {
      throw LegacyImportException('export', '${error.message}');
    }
    try {
      await importLegacyExport(File(path), database: database, storage: storage);
    } on LegacyImportException {
      rethrow;
    } catch (error) {
      throw LegacyImportException('import', '${error.runtimeType}');
    }
    await _setState('done');
  }

  /// The user goes on without the old data. It isn't removed.
  Future<void> skip() => _setState('skipped');

  Future<void> _setState(String state) => _channel.invokeMethod<void>('setState', state);

  /// Removes the old version's data too, when the user deletes theirs.
  Future<void> clear() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('clear');
    } on MissingPluginException {
      // a test
    }
  }
}

/// Reads the export (see LegacyImportPlugin.kt for its lines). The records
/// replace what the database has in the old version's stores; the whole
/// import is undone if any line is wrong or missing.
Future<void> importLegacyExport(
  File file, {
  required PoolatoDatabase database,
  required LocalStorage storage,
}) async {
  Map<String, dynamic>? localStorageData;
  final imported = <String, int>{};

  await database.transaction(() async {
    Map<String, dynamic>? counts;
    final lines = file.openRead().transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lines) {
      final entry = jsonDecode(line) as Map<String, dynamic>;
      switch (entry['type']) {
        case 'localStorage':
          localStorageData = entry['data'] as Map<String, dynamic>;
        case 'stores':
          for (final store in entry['stores'] as List) {
            if (specByStore.containsKey(store)) await database.clearStore('$store');
          }
        case 'records':
          final store = entry['store'] as String;
          final records = entry['records'] as List;
          imported[store] = (imported[store] ?? 0) + records.length;
          // a store this version doesn't know has nothing to show it
          if (!specByStore.containsKey(store)) continue;
          for (final record in records) {
            await database.putRecord(store, record as Map<String, dynamic>);
          }
        case 'done':
          counts = entry['counts'] as Map<String, dynamic>;
      }
    }

    if (counts == null || localStorageData == null) throw const LegacyImportException('import', 'incomplete file');
    for (final MapEntry(key: store, value: count) in counts.entries) {
      if ((imported[store] ?? 0) != count) throw LegacyImportException('import', 'missing records in $store');
    }
    // the ones the app relies on, as on every start
    await database.insertDefaultCategories();
  });

  await storage.importAll({
    for (final MapEntry(:key, :value) in localStorageData!.entries)
      if (value is String) key: value,
  });
}
