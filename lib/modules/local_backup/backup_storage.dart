// Port of modules/local-backup/backup-storage.js: where the backup files are.
// The browser storage isn't ported (the Vue app stays for the web).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;

import '../../plugins/local_backup_storage.dart';
import '../storage_manager/local_storage.dart';
import 'backup_data.dart';

const String _directoryKey = 'localBackupDirectory';
const String _documentsPath = 'Poolato/backups';
final RegExp _fileNamePattern = RegExp(r'^Backup\.poolato\..+\.json$');

class BackupEntry {
  const BackupEntry({required this.id, required this.name, required this.size, required this.modifiedAt});
  final String id;
  final String name;
  final int size;

  /// Milliseconds; null when unknown.
  final int? modifiedAt;
}

List<BackupEntry> _sortByNewest(Iterable<BackupEntry> entries) =>
    [...entries.where((entry) => _fileNamePattern.hasMatch(entry.name))]
      ..sort((a, b) => (b.modifiedAt ?? 0).compareTo(a.modifiedAt ?? 0));

abstract class BackupStorage {
  /// Shown to the user.
  String get path;

  Future<void> save(String name, String content);
  Future<List<BackupEntry>> list();
  Future<String> read(BackupEntry entry);
  Future<void> remove(BackupEntry entry);
}

/// Folder selected by the user (Storage Access Framework)
class DirectoryBackupStorage implements BackupStorage {
  const DirectoryBackupStorage({required this.uri, required this.path});
  final String uri;
  @override
  final String path;

  @override
  Future<void> save(String name, String content) =>
      LocalBackupStorage.writeFile(uri: uri, name: name, data: content);

  @override
  Future<List<BackupEntry>> list() async => _sortByNewest([
        for (final file in await LocalBackupStorage.listFiles(uri))
          BackupEntry(
            id: '${file['uri']}',
            name: '${file['name']}',
            size: (file['size'] as num?)?.toInt() ?? 0,
            modifiedAt: (file['modifiedAt'] as num?)?.toInt(),
          ),
      ]);

  @override
  Future<String> read(BackupEntry entry) => LocalBackupStorage.readFile(entry.id);

  @override
  Future<void> remove(BackupEntry entry) => LocalBackupStorage.deleteFile(entry.id);
}

/// Default public Documents folder, used until the user selects another one.
/// The same folder as the Vue app, whose files show here after an update.
class DocumentsBackupStorage implements BackupStorage {
  const DocumentsBackupStorage();

  @override
  String get path => 'Documents/$_documentsPath';

  Future<Directory> _directory() async {
    if (!await LocalBackupStorage.ensureStoragePermission()) {
      throw const BackupError('برای ذخیره فایل پشتیبان، اجازه دسترسی به حافظه لازم است.');
    }
    return Directory('${await LocalBackupStorage.documentsPath()}/$_documentsPath');
  }

  @override
  Future<void> save(String name, String content) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    await File('${directory.path}/$name').writeAsString(content, flush: true);
  }

  @override
  Future<List<BackupEntry>> list() async {
    final directory = await _directory();
    if (!await directory.exists()) return [];
    final entries = <BackupEntry>[];
    await for (final file in directory.list()) {
      if (file is! File) continue;
      final stat = await file.stat();
      entries.add(BackupEntry(
        id: file.path,
        name: file.uri.pathSegments.last,
        size: stat.size,
        modifiedAt: stat.modified.millisecondsSinceEpoch,
      ));
    }
    return _sortByNewest(entries);
  }

  @override
  Future<String> read(BackupEntry entry) async {
    await _directory(); // the permission
    return File(entry.id).readAsString();
  }

  @override
  Future<void> remove(BackupEntry entry) async {
    await _directory(); // the permission
    await File(entry.id).delete();
  }
}

/// Returns the storage of the currently selected backup location
Future<BackupStorage> getBackupStorage() async {
  final saved = jsonDecode(localStorage.getItem(_directoryKey) ?? 'null');
  if (saved is! Map) return const DocumentsBackupStorage();

  // Permission can be revoked by the user or lost when the folder is removed
  if (!await LocalBackupStorage.hasDirectoryAccess('${saved['uri']}')) {
    localStorage.removeItem(_directoryKey);
    return const DocumentsBackupStorage();
  }
  return DirectoryBackupStorage(uri: '${saved['uri']}', path: '${saved['path']}');
}

/// Lets the user pick a new backup folder. Null when the user cancelled.
Future<BackupStorage?> changeBackupDirectory() async {
  try {
    final directory = await LocalBackupStorage.pickDirectory();
    localStorage.setItem(_directoryKey, jsonEncode(directory));
    return DirectoryBackupStorage(uri: '${directory['uri']}', path: '${directory['path']}');
  } on PlatformException catch (error) {
    if (error.code == 'CANCELLED') return null;
    rethrow;
  }
}
