// Port of modules/local-backup/index.js.
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../libs/jalaali.dart';
import 'backup_data.dart';
import 'backup_storage.dart';
import 'last_backup.dart';

export 'backup_data.dart' show BackupError;
export 'backup_storage.dart' show BackupEntry, BackupStorage, changeBackupDirectory, getBackupStorage;
export 'last_backup.dart' show getLastBackupDate;

String _pad(int value) => '$value'.padLeft(2, '0');

/// e.g. Backup.poolato.1405_05_29_14-30-05.json
String generateBackupFileName([DateTime? date]) {
  date ??= DateTime.now();
  final (:jy, :jm, :jd) = toJalaali(date);
  final time = [date.hour, date.minute, date.second].map(_pad).join('-');
  return 'Backup.poolato.${jy}_${_pad(jm)}_${_pad(jd)}_$time.json';
}

/// Creates an encrypted backup of all app data and stores it in the selected
/// location ([getBackupStorage]).
Future<void> createBackup(BackupStorage storage) async {
  final content = await serializeBackup();
  await storage.save(generateBackupFileName(), content);
  setLastBackupDate();
}

/// Replaces all app data with a backup file content: a stored one's
/// (`storage.read(entry)`) or that of a file the user picked.
Future<void> restoreBackup(String content) async => restoreBackupData(await parseBackup(content));

/// Opens the system share sheet with a stored backup file. A copy in the
/// app's cache can be shared whatever folder the backup itself is in.
Future<void> shareBackup(BackupStorage storage, BackupEntry entry) async {
  final content = await storage.read(entry);
  final file = File('${(await getTemporaryDirectory()).path}/${entry.name}');
  await file.writeAsString(content, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: 'application/json')],
    title: 'اشتراک‌گذاری فایل پشتیبان',
    subject: entry.name,
  ));
}

/// Deletes a stored backup file
Future<void> deleteBackup(BackupStorage storage, BackupEntry entry) => storage.remove(entry);
