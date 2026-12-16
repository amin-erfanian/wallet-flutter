// Port of modules/local-backup/last-backup.js. The rest of local-backup
// (createBackup calls setLastBackupDate) is ported in Phase 14.
import '../storage_manager/local_storage.dart';

const String _lastBackupKey = 'lastLocalBackupDate';

void setLastBackupDate([int? date]) => localStorage.setItem(
      _lastBackupKey,
      '${date ?? DateTime.now().millisecondsSinceEpoch}',
    );

/// Time of the last backup made in this app, without touching the storage
/// (listing it may ask for a permission). Null when no backup was made yet.
int? getLastBackupDate() {
  final value = num.tryParse(localStorage.getItem(_lastBackupKey) ?? '');
  return (value == null || value == 0) ? null : value.toInt();
}
