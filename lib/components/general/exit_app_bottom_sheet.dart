// Port of components/general/exit-app-bottom-sheet.vue.
// Opened by a back press on the dashboard (useBackButton.composable.js, see
// main_layout.dart). Offers a sync (only when it can run right away: logged
// in, sync activated, premium) and a local backup before exiting.
//
// - A second back press while the sheet is open exits the app instead of
//   closing it ([BackButtonListener] takes the system back before the route).
// - While a sync or backup runs the sheet can't be dismissed
//   (`:dismissible="!isBusy"`).
// - It opens once the premium check is done (the Vue `isShown`), so the sync
//   row never appears after the sheet is laid out.
//
// The local backup row needs modules/local-backup (Phase 14). Until
// [ExitAppHooks.createBackup] is set it is left out.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../modules/local_backup/last_backup.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../stores/user/user_notifier.dart';
import '../../sync_service/sync_service.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/get_time_difference_utilities.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';

/// modules/local-backup: what the backup row runs. Set in Phase 14.
class ExitAppHooks {
  /// `createBackup(await getBackupStorage())`. Throw a [BackupErrorMessage]
  /// to show its message as is (the JS BackupError).
  static Future<void> Function()? createBackup;
}

/// The JS `BackupError`: its message is shown to the user as is.
class BackupErrorMessage implements Exception {
  const BackupErrorMessage(this.message);
  final String message;
  @override
  String toString() => message;
}

bool _isOpen = false;

/// Whether the exit sheet is open (the JS `isExitSheetOpen`).
bool get isExitSheetOpen => _isOpen;

/// `isExitSheetOpen.value = true`. Ignored while it is open.
Future<void> showExitAppBottomSheet(BuildContext context) async {
  if (_isOpen) return;
  _isOpen = true;
  try {
    final isPremium = await isPremiumUser();
    if (!context.mounted) return;
    await showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      builder: (_) => ExitAppBottomSheet(isPremium: isPremium),
    );
  } finally {
    _isOpen = false;
  }
}

void _exitApp() => SystemNavigator.pop();

class ExitAppBottomSheet extends ConsumerStatefulWidget {
  const ExitAppBottomSheet({super.key, required this.isPremium});
  final bool isPremium;

  @override
  ConsumerState<ExitAppBottomSheet> createState() => _ExitAppBottomSheetState();
}

class _ExitAppBottomSheetState extends ConsumerState<ExitAppBottomSheet> {
  bool _isSyncing = false;
  bool _isSynced = false;
  bool _isBackingUp = false;
  bool _isBackedUp = false;
  bool get _isBusy => _isSyncing || _isBackingUp;

  late String _lastSyncPhrase;
  late String _lastBackupPhrase;

  @override
  void initState() {
    super.initState();
    _updatePhrases();
  }

  String _toPhrase(Object? date) =>
      (date == null || date == '') ? 'هرگز' : getTimeDifference(date, DateTime.now());

  // read on every open: either may have run since the last one
  void _updatePhrases() {
    _lastSyncPhrase = _toPhrase(localStorage.getItem('lastSyncDate'));
    _lastBackupPhrase = _toPhrase(getLastBackupDate());
  }

  Future<void> _handleSync() async {
    if (_isBusy) return;
    setState(() => _isSyncing = true);
    try {
      await initialSync();
      _isSynced = true;
      _updatePhrases();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error syncing before exit'});
      toast.error('خطا در همگام‌سازی. لطفا دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _handleBackup() async {
    final createBackup = ExitAppHooks.createBackup;
    if (_isBusy || createBackup == null) return;
    setState(() => _isBackingUp = true);
    try {
      await createBackup();
      _isBackedUp = true;
      _updatePhrases();
    } on BackupErrorMessage catch (error) {
      toast.error(error.message);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error backing up before exit'});
      toast.error('خطا در ایجاد فایل پشتیبان. لطفا دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    // sync is only offered when it can run right away, no login or purchase
    final canSync = user.isLoggedIn && user.data['syncActivation'] == true && widget.isPremium;
    final canBackup = ExitAppHooks.createBackup != null;

    final options = <Widget>[
      if (canSync)
        _ExitOption(
          icon: 'sync',
          title: 'همگام‌سازی',
          date: 'آخرین همگام‌سازی: $_lastSyncPhrase',
          isRunning: _isSyncing,
          isDone: _isSynced,
          disabled: _isBusy,
          onTap: _handleSync,
        ),
      if (canBackup)
        _ExitOption(
          icon: 'folder',
          title: 'پشتیبان محلی',
          date: 'آخرین پشتیبان: $_lastBackupPhrase',
          isRunning: _isBackingUp,
          isDone: _isBackedUp,
          disabled: _isBusy,
          onTap: _handleBackup,
        ),
    ];

    return BackButtonListener(
      // A second back press while the exit sheet is open exits instead of
      // closing the sheet
      onBackButtonPressed: () async {
        _exitApp();
        return true;
      },
      child: PopScope(
        canPop: !_isBusy,
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(4), space(8), space(4), space(4)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BaseIcon('document-cloud', size: 41, color: p.textOnMain30),
              SizedBox(height: space(4)),
              Text(
                'قبل از خروج، پشتیبان‌گیری کنید',
                textAlign: TextAlign.center,
                style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain10),
              ),
              if (options.isNotEmpty) ...[
                SizedBox(height: space(5)),
                Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: p.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(Radii.r4x),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < options.length; i++)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            border: i < options.length - 1
                                ? Border(bottom: BorderSide(color: p.border10))
                                : null,
                          ),
                          child: options[i],
                        ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: space(5)),
              BaseButton(
                isBlock: true,
                size: ButtonSize.medium,
                disabled: _isBusy,
                backgroundColor: p.surfaceContainerHigh,
                onPressed: _exitApp,
                child: Text('خروج', style: TextStyle(color: p.textOnMain10)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExitOption extends StatelessWidget {
  const _ExitOption({
    required this.icon,
    required this.title,
    required this.date,
    required this.isRunning,
    required this.isDone,
    required this.disabled,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String date;
  final bool isRunning;
  final bool isDone;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: disabled ? null : onTap,
      child: Padding(
        padding: EdgeInsets.all(space(3)),
        child: Row(
          children: [
            BaseIcon(icon, size: 24, color: p.textOnMain20),
            SizedBox(width: space(3)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10)),
                  SizedBox(height: space(1)),
                  Text(date, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                ],
              ),
            ),
            SizedBox(width: space(3)),
            if (isRunning)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.primary),
              )
            else
              BaseIcon(
                isDone ? 'tick' : 'chevron-left',
                size: 20,
                color: isDone ? p.primary : p.textOnMain30,
              ),
          ],
        ),
      ),
    );
  }
}
