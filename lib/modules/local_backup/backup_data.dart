// Port of modules/local-backup/backup-data.js: the content of a backup file.
// The same file format as the Vue app, so either app restores the other's.
import 'dart:convert';
import 'dart:isolate';

import '../../config/app_info.dart';
import '../../index_db/database_provider.dart';
import '../../index_db/index_db.dart';
import '../../libs/cipher.dart';

const String _backupType = 'poolato-local-backup';
const int _backupFormatVersion = 1;

/// `db.version` of walletDB in the Vue app, whose stores [tableSpecs] mirror.
const int _walletDbVersion = 16;

/// Its message is shown to the user as is.
class BackupError implements Exception {
  const BackupError(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef BackupStores = Map<String, List<Map<String, dynamic>>>;

/// Reads every object store of the app database and returns an encrypted
/// backup file content. Metadata stays readable so a file can be identified
/// without decrypting it.
Future<String> serializeBackup() async {
  final db = dbPromise;
  final stores = await db.transaction(() async => {
        for (final spec in tableSpecs) spec.storeName: await db.getAllRecords(spec.storeName),
      });
  final createdAt = DateTime.now().millisecondsSinceEpoch;
  return _encode(stores, createdAt);
}

// Off the UI thread. A function of its own, so the closure holds only these.
Future<String> _encode(BackupStores stores, int createdAt) => Isolate.run(() => jsonEncode({
      'type': _backupType,
      'formatVersion': _backupFormatVersion,
      'appVersion': appVersion,
      'dbVersion': _walletDbVersion,
      'createdAt': createdAt,
      'payload': cipher.encrypt(stores),
    }));

/// Validates and decrypts a backup file content. Completes with the records
/// grouped by object store name.
Future<BackupStores> parseBackup(String content) => Isolate.run(() => _parse(content));

BackupStores _parse(String content) {
  const invalidFile = BackupError('فایل انتخاب شده یک فایل پشتیبان معتبر نیست.');
  final Object? envelope;
  try {
    envelope = jsonDecode(content);
  } on FormatException {
    throw invalidFile;
  }
  if (envelope is! Map || envelope['type'] != _backupType || envelope['payload'] is! String) throw invalidFile;

  final Object? stores;
  try {
    stores = cipher.decrypt(envelope['payload'] as String);
  } on FormatException {
    throw const BackupError('رمزگشایی فایل پشتیبان با خطا مواجه شد.');
  }
  if (stores is! Map) throw const BackupError('اطلاعات فایل پشتیبان معتبر نیست.');

  return {
    for (final MapEntry(:key, :value) in stores.entries)
      if (value is List)
        '$key': [for (final record in value) Map<String, dynamic>.from(record as Map)],
  };
}

/// Replaces all app data with the given backup records in a single
/// transaction, so a failure leaves the current data untouched. Stores the
/// backup doesn't have (an older one) end up empty.
Future<void> restoreBackupData(BackupStores stores) async {
  final db = dbPromise;
  await db.transaction(() async {
    for (final spec in tableSpecs) {
      await db.clearStore(spec.storeName);
      await db.putRecords(spec.storeName, stores[spec.storeName] ?? const []);
    }
  });
}
