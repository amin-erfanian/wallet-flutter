// Port of components/view-component/tools/profile/reset-data-otp.vue.
// Sheet route `reset-data-otp` (content size). `?title=` carries the header
// text (profile.vue passes one with the phone number).
//
// In Vue the parent ran the request on `complete` (deleteUserServerAndLocalData)
// and passed `isLoading` back; a route cannot get a prop back from its
// opener, so the sheet runs the same store action itself:
// userStore.confirmDeleteUserServerData({ code }) → close the sheet. The store
// then wiped local data and reloaded the page, which is [reloadApp] here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../router/transitions.dart';
import '../../../../stores/user/user_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/reload_app.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../general/otp.dart';
import '../../../general/otp_resend.dart';

const String kResetDataOtpDefaultTitle = 'کد تایید را وارد کنید.';

BottomSheetPage<void> resetDataOtpSheetPage(GoRouterState state) =>
    BottomSheetPage<void>(
      key: state.pageKey,
      name: state.name,
      size: const SheetSize.content(),
      child: ResetDataOtp(
        title: state.uri.queryParameters['title'] ?? kResetDataOtpDefaultTitle,
      ),
    );

class ResetDataOtp extends ConsumerStatefulWidget {
  const ResetDataOtp({super.key, this.title = kResetDataOtpDefaultTitle});

  final String title;

  @override
  ConsumerState<ResetDataOtp> createState() => _ResetDataOtpState();
}

class _ResetDataOtpState extends ConsumerState<ResetDataOtp> {
  String _otpCode = '';
  bool _isLoading = false;

  Future<void> _handleComplete([String? _]) async {
    if (_isLoading) return;
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    setState(() => _isLoading = true);
    try {
      await ref
          .read(userProvider.notifier)
          .confirmDeleteUserServerData({'code': _otpCode});
      if (navigator.canPop()) navigator.pop();
      reloadApp(ref, router, location: '/tools');
    } catch (_) {
      // toasted by the store; the sheet stays open
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool?> _handleResend() async {
    await ref.read(userProvider.notifier).deleteUserServerData();
    if (mounted) setState(() => _otpCode = '');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(10), horizontal: space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
          ),
          SizedBox(height: space(4)),
          OtpInput(
            value: _otpCode,
            onChanged: (v) => setState(() => _otpCode = v),
            length: 5,
            onComplete: _handleComplete,
          ),
          SizedBox(height: space(4)),
          BaseButton(
            size: ButtonSize.medium,
            isBlock: true,
            isLoading: _isLoading,
            onPressed: _handleComplete,
            child: const Text('تایید'),
          ),
          SizedBox(height: space(4)),
          OtpResend(resend: _handleResend),
        ],
      ),
    );
  }
}
