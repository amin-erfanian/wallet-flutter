// Port of components/general/update-modal.vue (mounted once by main.layout.vue).
// On mount it asks the server (/app-info) for the release version. If newer
// and not dismissed for this "<current>-<release>" pair, a BaseModal shows.
//
// This is the native app, so (as in the Capacitor build) isNative = true and
// isAutoUpdate (web / PWA) = false:
// - hint: "برای داشتن تجربه کاربری بهتر ...";
// - critical release: persistent modal and a disabled
//   "به‌روزرسانی الزامی است" button (the user cannot dismiss it; ported as is);
// - otherwise "متوجه شدم" stores `dismissed-version` and closes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../modules/storage_manager/local_storage.dart';
import '../../stores/application/application_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_button.dart';
import '../common/base/base_modal.dart';

const String _kHintNative =
    'برای داشتن تجربه کاربری بهتر چند دقیقه زمان بذار و پولاتو رو به‌روزرسانی کن.';

String _dismissKey(UpdateInfo info) =>
    '${info.currentVersion}-${info.releaseVersion}';

bool _shouldShowModal(UpdateInfo info) =>
    localStorage.getItem('dismissed-version') != _dismissKey(info);

/// `checkForUpdates()` from the Vue onMounted hook.
Future<void> checkForUpdates(BuildContext context, WidgetRef ref) async {
  final updateInfo = await ref.read(applicationProvider.notifier).hasUpdate();
  if (!updateInfo.hasUpdate) {
    debugPrint('[Update Modal] No update available');
    return;
  }
  if (!_shouldShowModal(updateInfo) || !context.mounted) return;

  final persistent = updateInfo.isCritical; // isNative && isCritical
  await showBaseModal<void>(
    context,
    persistent: persistent,
    builder: (context) => UpdateModalContent(updateInfo: updateInfo),
  );
}

class UpdateModalContent extends StatelessWidget {
  const UpdateModalContent({super.key, required this.updateInfo});

  final UpdateInfo updateInfo;

  void _confirm(BuildContext context) {
    localStorage.setItem('dismissed-version', _dismissKey(updateInfo));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isCritical = updateInfo.isCritical;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 272),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('نسخه جدید پولاتو منتشر شده!'),
              SizedBox(height: space(3)),
              Text(
                _kHintNative,
                style:
                    PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
              ),
            ],
          ),
        ),
        SizedBox(height: space(10)),
        Opacity(
          opacity: isCritical ? 0.5 : 1,
          child: BaseButton(
            isBlock: true,
            disabled: isCritical,
            onPressed: () => _confirm(context),
            child: Text(isCritical ? 'به‌روزرسانی الزامی است' : 'متوجه شدم'),
          ),
        ),
      ],
    );
  }
}
