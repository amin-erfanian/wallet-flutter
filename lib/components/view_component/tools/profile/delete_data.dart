// Port of components/view-component/tools/profile/delete-data.vue (1.25; the
// delete-data part of the old profile page, now opened from settings).
// Deleting all of the user's data: a logged-in user's data is also on the
// server, which takes a code sent by SMS (the reset-data-otp sheet); a
// guest's is only on the device (deleteLocalData, then the app reloads).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../router/config/route_names.dart';
import '../../../../stores/user/user_notifier.dart';
import '../../../../utilities/reload_app.dart';
import '../../../general/confirmation_modal.dart';

/// Browser rendering of a text node: runs of whitespace collapse to one
/// space and the ends are trimmed (the JS template literals contain
/// newlines + indentation).
String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

const _title = '⚠️شما در حال حذف تمامی داده‌های خود از جمله کیف پول‌ها، تراکنش‌ها و .. هستید.';

Future<void> showDeleteData(BuildContext context, WidgetRef ref) async {
  final isLoggedIn = ref.read(userProvider).isLoggedIn;
  final router = GoRouter.of(context);
  var openOtp = false;
  var deletedLocally = false;

  await showConfirmationModal(
    context,
    title: _title,
    hint: _collapse(
      'تمامی داده‌های شما از روی دستگاه ${isLoggedIn ? 'و همچنین از روی سرورهای پولاتو' : ''} برای همیشه پاک خواهند شد.\n'
      '${!isLoggedIn ? '\nدر صورتی که داده‌های خود را در سرورهای پولاتو ذخیره کرده‌اید و میخواهید آنها را نیز حذف کنید، لطفا ابتدا وارد شوید.' : ''}',
    ),
    confirmText: isLoggedIn ? 'تایید' : 'حذف کن',
    cancelText: 'بیخیال',
    variant: ConfirmationVariant.danger,
    onConfirm: () async {
      final user = ref.read(userProvider.notifier);
      if (isLoggedIn) {
        await user.deleteUserServerData();
        openOtp = true;
      } else {
        await user.deleteLocalData();
        deletedLocally = true;
      }
    },
  );

  if (!context.mounted) return;
  if (openOtp) {
    final phone = ref.read(userProvider).get<String>('phone') ?? '';
    await router.pushNamed(RouteNames.resetDataOtp, queryParameters: {
      'title': _collapse(
          'برای نهایی سازی حذف داده‌ها از روی سرورهای پولاتو، کد تایید ارسال\n    شده به شماره $phone را وارد کنید.'),
    });
  } else if (deletedLocally) {
    // userStore.deleteLocalData() ends with window.location.reload()
    reloadApp(ref, router, location: router.routerDelegate.currentConfiguration.uri.toString());
  }
}
