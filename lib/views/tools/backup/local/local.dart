// Port of views/tools/backup/local/local.vue: makes, lists, restores, shares
// and deletes backup files. The browser's own texts (downloads) aren't ported.
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../components/common/base/base_button.dart';
import '../../../../components/common/base/base_icon.dart';
import '../../../../components/common/base/base_return_header.dart';
import '../../../../components/general/action_bottom_sheet.dart';
import '../../../../components/general/confirmation_modal.dart';
import '../../../../components/general/loading_spinner.dart';
import '../../../../components/general/restore_backup_modal.dart';
import '../../../../components/shared/backup_file_item.dart';
import '../../../../modules/local_backup/local_backup.dart';
import '../../../../plugins/toast/toast.dart';
import '../../../../sync_service/sync_service.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/error_reporter.dart';
import '../../../../utilities/persian_digits.dart';

class LocalBackupView extends StatefulWidget {
  const LocalBackupView({super.key});

  @override
  State<LocalBackupView> createState() => _LocalBackupViewState();
}

class _LocalBackupViewState extends State<LocalBackupView> {
  BackupStorage? _storage;
  List<BackupEntry> _backups = const [];

  bool _isLoadingList = false;
  bool _isCreating = false;
  bool _isRestoring = false;
  bool get _isBusy => _isCreating || _isRestoring;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  void _handleError(Object error, StackTrace stack, String where, String fallbackMessage) {
    if (error is BackupError) {
      toast.error(error.message);
      return;
    }
    reportError(error, stackTrace: stack, context: {'where': where});
    toast.error(fallbackMessage);
  }

  Future<void> _loadBackups() async {
    setState(() => _isLoadingList = true);
    try {
      final storage = await getBackupStorage();
      _storage = storage;
      _backups = await storage.list();
    } catch (error, stack) {
      _backups = const [];
      _handleError(error, stack, 'Error loading local backups', 'خطا در دریافت لیست فایل‌های پشتیبان.');
    } finally {
      if (mounted) setState(() => _isLoadingList = false);
    }
  }

  Future<void> _handleChangeDirectory() async {
    try {
      final storage = await changeBackupDirectory();
      if (storage == null || !mounted) return;
      await _loadBackups();
    } catch (error, stack) {
      _handleError(error, stack, 'Error changing backup directory', 'خطا در انتخاب مسیر ذخیره‌سازی.');
    }
  }

  Future<void> _handleCreateBackup() async {
    final storage = _storage;
    if (_isBusy || storage == null) return;
    setState(() => _isCreating = true);
    try {
      await createBackup(storage);
      toast.success('فایل پشتیبان با موفقیت ایجاد شد.');
      if (mounted) await _loadBackups();
    } catch (error, stack) {
      _handleError(
          error, stack, 'Error creating local backup', 'خطا در ایجاد فایل پشتیبان. لطفا دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  void _openRestoreModal(BackupFileItem file, Future<String> Function() read) =>
      showRestoreBackupModal(context, file: file, onConfirm: () => _handleRestore(read));

  /// "بازیابی از فایل دیگر". Any file can be picked: not every file manager
  /// knows .json, and would keep the user from choosing it.
  Future<void> _handleFileSelect() async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final size = await file.length();
      int? modifiedAt;
      try {
        modifiedAt = (await file.xFile.lastModified()).millisecondsSinceEpoch;
      } catch (_) {
        // not every document tells it
      }
      if (!mounted) return;
      _openRestoreModal(
        BackupFileItem(name: file.name, size: size ?? 0, modifiedAt: modifiedAt),
        // like File.text(): what isn't UTF-8 becomes unreadable, not an error
        () async => utf8.decode(await file.readAsBytes(), allowMalformed: true),
      );
    } catch (error, stack) {
      _handleError(
          error, stack, 'Error picking a backup file', 'خطا در بازیابی اطلاعات. لطفا دوباره تلاش کنید.');
    }
  }

  Future<bool> _handleRestore(Future<String> Function() read) async {
    if (_isRestoring) return false;
    if (mounted) setState(() => _isRestoring = true);
    try {
      await restoreBackup(await read());

      // a backup holds the balances as they were, derive them again
      await prepareBalances();
      reloadAppData().ignore();
      toast.success('اطلاعات با موفقیت بازیابی شد.');
      return true;
    } catch (error, stack) {
      _handleError(
          error, stack, 'Error restoring local backup', 'خطا در بازیابی اطلاعات. لطفا دوباره تلاش کنید.');
      return false;
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _openOptions(BackupEntry backup) async {
    final action = await showAlterBottomAction(
      context,
      title: backup.name,
      editTitle: 'اشتراک‌گذاری',
      deleteTitle: 'حذف',
    );
    if (!mounted) return;
    if (action == 'edit') await _handleShare(backup);
    if (action == 'delete') await _openDeleteModal(backup);
  }

  Future<void> _handleShare(BackupEntry backup) async {
    try {
      await shareBackup(_storage!, backup);
    } catch (error, stack) {
      _handleError(error, stack, 'Error sharing local backup', 'خطا در اشتراک‌گذاری فایل پشتیبان.');
    }
  }

  Future<void> _openDeleteModal(BackupEntry backup) => showConfirmationModal(
        context,
        variant: ConfirmationVariant.danger,
        title: 'آیا نسبت به حذف این فایل پشتیبان اطمینان دارید؟',
        hint: 'فایل پشتیبان برای همیشه از حافظه گوشی حذف خواهد شد.',
        confirmText: 'حذف کن!',
        cancelText: 'نه! بیخیال',
        onConfirm: () async {
          try {
            await deleteBackup(_storage!, backup);
          } catch (error, stack) {
            _handleError(error, stack, 'Error deleting local backup', 'خطا در حذف فایل پشتیبان.');
            rethrow; // keeps the modal open
          }
          if (mounted) setState(() => _backups = [..._backups.where((b) => b.id != backup.id)]);
          toast.success('فایل پشتیبان حذف شد.');
        },
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const BaseReturnHeader(title: 'پشتیبان‌گیری داده‌ها', returnPath: '/tools'),
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(space(4)),
            children: [
              _container([
                _location(),
                Padding(
                  padding: EdgeInsets.only(top: space(1)),
                  child: BaseButton(
                    key: const ValueKey('backup-create'),
                    isBlock: true,
                    prependIcon: 'add',
                    size: ButtonSize.medium,
                    isLoading: _isCreating,
                    disabled: _storage == null || _isBusy,
                    onPressed: _handleCreateBackup,
                    child: const Text('ایجاد پشتیبان جدید'),
                  ),
                ),
                BaseButton(
                  key: const ValueKey('backup-restore-file'),
                  isBlock: true,
                  size: ButtonSize.medium,
                  backgroundColor: context.palette.secondary,
                  disabled: _isBusy,
                  onPressed: _handleFileSelect,
                  child: const Text('بازیابی از فایل دیگر'),
                ),
              ]),
              SizedBox(height: space(5)),
              _container([_historyHeader(), ..._history()]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _container(List<Widget> children) => Container(
        padding: EdgeInsets.all(space(2)),
        decoration: BoxDecoration(
          color: context.palette.surfaceContainer,
          borderRadius: BorderRadius.circular(space(4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: space(3),
          children: children,
        ),
      );

  Widget _location() {
    final p = context.palette;
    return Row(
      spacing: space(3),
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(Radii.r2x),
          ),
          child: BaseIcon('folder', size: 22, color: p.textOnMain20),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: space(1),
            children: [
              Text('مسیر ذخیره‌سازی', style: PoolatoTypography.vBodySmall.copyWith(color: p.textOnMain30)),
              Text(
                _storage?.path ?? '',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.right,
                style: PoolatoTypography.vLabelMedium.copyWith(color: p.textOnMain10),
              ),
            ],
          ),
        ),
        BaseButton(
          key: const ValueKey('backup-change-directory'),
          variant: ButtonVariant.tonal,
          size: ButtonSize.medium,
          backgroundColor: p.surfaceContainerHigh,
          disabled: _isBusy,
          onPressed: _handleChangeDirectory,
          child: Text('تغییر آدرس', style: _isBusy ? null : TextStyle(color: p.textOnMain20)),
        ),
      ],
    );
  }

  Widget _historyHeader() {
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text('تاریخچه پشتیبان‌ها',
              style: PoolatoTypography.vTitleSmall.copyWith(color: p.textOnMain10)),
        ),
        Container(
          padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
          decoration: BoxDecoration(
            color: p.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(Radii.r2x),
          ),
          child: Text('${toPersianDigits(_backups.length)} نسخه',
              style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
        ),
      ],
    );
  }

  List<Widget> _history() {
    final p = context.palette;
    if (_isLoadingList) {
      return [
        Padding(
          padding: EdgeInsets.symmetric(vertical: space(4)),
          child: const Center(child: LoadingSpinner()),
        ),
      ];
    }
    if (_backups.isEmpty) {
      return [
        Padding(
          padding: EdgeInsets.symmetric(vertical: space(4)),
          child: Text(
            'هنوز هیچ نسخه پشتیبانی در این مسیر ذخیره نشده است.',
            textAlign: TextAlign.center,
            style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30, height: 1.6),
          ),
        ),
      ];
    }
    return [
      Column(
        spacing: space(2),
        // tapping a backup restores it; share / delete are in its menu
        children: [for (final backup in _backups) _backup(backup)],
      ),
    ];
  }

  Widget _backup(BackupEntry backup) {
    final p = context.palette;
    BackupFileItem item({Widget? append}) =>
        BackupFileItem(name: backup.name, size: backup.size, modifiedAt: backup.modifiedAt, append: append);
    return GestureDetector(
      key: ValueKey('backup-${backup.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: _isBusy ? null : () => _openRestoreModal(item(), () => _storage!.read(backup)),
      child: Container(
        padding: EdgeInsets.all(space(3)),
        decoration: BoxDecoration(
          color: p.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Radii.r3x),
        ),
        child: item(
          append: Semantics(
            button: true,
            label: 'گزینه‌ها',
            child: GestureDetector(
              key: ValueKey('backup-options-${backup.name}'),
              behavior: HitTestBehavior.opaque,
              // while busy it takes the tap and does nothing
              onTap: () => _isBusy ? null : _openOptions(backup),
              child: Opacity(
                opacity: _isBusy ? 0.5 : 1,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(child: BaseIcon('dots', size: 20, color: p.textOnMain20)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
