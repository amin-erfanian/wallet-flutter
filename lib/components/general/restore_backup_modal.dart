// Port of components/general/restore-backup-modal.vue.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_modal.dart';
import '../shared/backup_file_item.dart';

/// [onConfirm] restores the file and completes with whether it worked: the
/// modal then closes, else it stays open. It can't be dismissed meanwhile.
Future<void> showRestoreBackupModal(
  BuildContext context, {
  required BackupFileItem file,
  required Future<bool> Function() onConfirm,
}) =>
    showBaseModal<void>(context, builder: (_) => _RestoreBackupContent(file: file, onConfirm: onConfirm));

class _RestoreBackupContent extends StatefulWidget {
  const _RestoreBackupContent({required this.file, required this.onConfirm});
  final BackupFileItem file;
  final Future<bool> Function() onConfirm;

  @override
  State<_RestoreBackupContent> createState() => _RestoreBackupContentState();
}

class _RestoreBackupContentState extends State<_RestoreBackupContent> {
  bool _isLoading = false;

  Future<void> _confirm() async {
    setState(() => _isLoading = true);
    final isRestored = await widget.onConfirm();
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (isRestored) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopScope(
      canPop: !_isLoading,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BaseIcon('history', size: 36, color: p.textOnMain30),
          SizedBox(height: space(3)),
          Text(
            'بازیابی اطلاعات پشتیبان؟',
            textAlign: TextAlign.center,
            style: PoolatoTypography.vTitleSmall.copyWith(color: p.textOnMain10),
          ),
          SizedBox(height: space(3)),
          Text(
            'با بازیابی این فایل، تمامی اطلاعات فعلی ثبت‌شده در برنامه پاک شده و اطلاعات این نسخه پشتیبان، جایگزین آن می‌شود.',
            textAlign: TextAlign.center,
            style: PoolatoTypography.vBodySmall.copyWith(color: p.textOnMain30),
          ),
          SizedBox(height: space(3)),
          Container(
            padding: EdgeInsets.all(space(3)),
            decoration: BoxDecoration(
              color: p.surfaceContainerLow,
              borderRadius: BorderRadius.circular(Radii.r4x),
            ),
            child: widget.file,
          ),
          SizedBox(height: space(5)),
          Row(
            spacing: space(2),
            children: [
              Expanded(
                child: BaseButton(
                  key: const ValueKey('restore-backup-cancel'),
                  isBlock: true,
                  size: ButtonSize.medium,
                  disabled: _isLoading,
                  backgroundColor: p.surfaceContainerHigh,
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('انصراف', style: _isLoading ? null : TextStyle(color: p.textOnMain20)),
                ),
              ),
              Expanded(
                child: BaseButton(
                  key: const ValueKey('restore-backup-confirm'),
                  isBlock: true,
                  size: ButtonSize.medium,
                  isLoading: _isLoading,
                  backgroundColor: p.error,
                  onPressed: _confirm,
                  child: const Text('بازیابی اطلاعات'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
