// Port of views/tools/passcode/passcode.vue (enable/disable + change passcode).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_expansion.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_toggle.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/application/application_notifier.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/error_reporter.dart';
import '../../lock_view.dart';

class PasscodeView extends ConsumerWidget {
  const PasscodeView({super.key});

  Future<void> _openSetPasscode(BuildContext context, WidgetRef ref) async {
    final confirmed = await context.pushNamed<String>(RouteNames.setPasscode);
    if (confirmed == null) return;
    try {
      // Unlock first so the guard does not bounce to /lock when the passcode appears.
      ref.read(applicationProvider.notifier).isAppUnlocked = true;
      ref.read(userProvider.notifier).setPasscode(hashPasscode(confirmed));
    } catch (e, s) {
      reportError(e, stackTrace: s, context: {'where': 'Failed to set passcode'});
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final passcode = ref.watch(userProvider).passcode;
    final enabled = passcode != null && passcode.isNotEmpty;
    final textStyle = PoolatoTypography.titleSmall.copyWith(color: p.textOnMain20);

    return Column(
      children: [
        const BaseReturnHeader(title: 'رمز ورود', returnPath: '/tools'),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: ListView(
                padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
                children: [
                  Text('تعیین رمز عبور', style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10)),
                  SizedBox(height: space(2)),
                  Text(
                    'با تعیین رمز عبور از اطلاعات خودتون محافظت کنید. فقط شما می‌تونین با وارد کردن رمز وارد برنامه پولاتو شده و به اطلاعاتتون دسترسی پیدا کنین.',
                    style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
                  ),
                  SizedBox(height: space(5)),
                  Container(
                    padding: EdgeInsets.all(space(4)),
                    decoration: BoxDecoration(
                      color: p.surfaceContainer,
                      borderRadius: BorderRadius.circular(space(4)),
                      boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
                    ),
                    child: BaseExpansion(
                      expanded: enabled,
                      defaultExpansion: false,
                      header: Padding(
                        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
                        child: Row(
                          children: [
                            Expanded(child: Text('فعال سازی رمز عبور', style: textStyle)),
                            BaseToggle(
                              checked: enabled,
                              onChanged: (_) {
                                if (enabled) {
                                  ref.read(userProvider.notifier).setPasscode(null);
                                } else {
                                  _openSetPasscode(context, ref);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      contentBelow: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openSetPasscode(context, ref),
                        child: Container(
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border10))),
                          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
                          child: Row(
                            children: [
                              Expanded(child: Text('تغییر رمز عبور', style: textStyle)),
                              Text('****', style: textStyle.copyWith(color: p.textOnMain30)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
