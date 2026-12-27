// Port of plugins/local-backup-storage.js: reads / writes backup files in a
// folder the user selected, via the Storage Access Framework
// (LocalBackupStoragePlugin.kt, same methods and payloads). The Kotlin plugin
// also covers what @capacitor/filesystem did for the public Documents folder:
// its path and, on Android 10 and older, the storage permission.
import 'package:flutter/services.dart';

import '../utilities/rec.dart';

class LocalBackupStorage {
  LocalBackupStorage._();

  static const channel = MethodChannel('poolato/local_backup_storage');

  static Future<Rec> _invoke(String method, [Map<String, Object?>? arguments]) async =>
      Map<String, dynamic>.from(await channel.invokeMethod<Map<Object?, Object?>>(method, arguments) ?? const {});

  /// `{uri, path}`. Fails with the code CANCELLED when nothing was picked.
  static Future<Rec> pickDirectory() => _invoke('pickDirectory');

  static Future<bool> hasDirectoryAccess(String uri) async =>
      (await _invoke('hasDirectoryAccess', {'uri': uri}))['granted'] == true;

  static Future<void> writeFile({required String uri, required String name, required String data}) =>
      _invoke('writeFile', {'uri': uri, 'name': name, 'data': data});

  /// `[{uri, name, size, modifiedAt}]`
  static Future<List<Rec>> listFiles(String uri) async => [
        for (final file in (await _invoke('listFiles', {'uri': uri}))['files'] as List? ?? const [])
          Map<String, dynamic>.from(file as Map),
      ];

  static Future<String> readFile(String uri) async => (await _invoke('readFile', {'uri': uri}))['data'] as String;

  static Future<void> deleteFile(String uri) => _invoke('deleteFile', {'uri': uri});

  /// Path of the public Documents folder (Directory.Documents).
  static Future<String> documentsPath() async => (await _invoke('documentsPath'))['path'] as String;

  /// Asks for the storage permission when it is needed and missing.
  static Future<bool> ensureStoragePermission() async =>
      (await _invoke('ensureStoragePermission'))['granted'] == true;
}
