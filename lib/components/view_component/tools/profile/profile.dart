// Port of components/view-component/tools/profile/profile.vue.
// Shown as the `profile` custom page (slide-up 0.3s) above the tools view.
//
// Behaviour kept from Vue:
// - edits go to a local copy; "ثبت تغییرات" (only while it differs from the
//   store) calls userStore.setProfileData. The header return arrow also saves
//   when changed; the Android back button (useBackLayer → changePageTo('main'))
//   closes WITHOUT saving. The server gets the profile on the next sync
//   (sync-service group 1: userStore.updateProfile()).
// - logout: confirmation modal (+ "همگام سازی و خروج" = initialSync first;
//   an incomplete sync cancels the logout with a toast),
//   then deleteDatabase + localStorage.clear() + reload, so the intro shows
//   again (the persisted `user` blob is gone).
// - delete data: confirmation modal; logged in → server request + the
//   reset-data-otp sheet; guest → userStore.deleteLocalData() + reload.
//
// Difference: after "ثبت تغییرات" the Vue local copy and the store shared one
// object, so later edits hit the store live. Here later edits show the
// button again and the return arrow saves them; the end result is the same.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../index_db/database_provider.dart';
import '../../../../modules/storage_manager/local_storage.dart';
import '../../../../plugins/toast/toast.dart';
import '../../../../router/config/route_names.dart';
import '../../../../stores/user/user_notifier.dart';
import '../../../../stores/user/user_state.dart';
import '../../../../sync_service/sync_service.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/is_premium_user_utilities.dart';
import '../../../../utilities/reload_app.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_expansion.dart';
import '../../../common/base/base_icon.dart';
import '../../../common/base/base_return_header.dart';
import '../../../common/base/base_select.dart';
import '../../../general/confirmation_modal.dart';
import '../../../general/date_picker.dart';
import '../../../general/profile_avatar.dart';

const List<BaseSelectOption<String>> kGenderTypes = [
  BaseSelectOption(name: 'مرد', value: 'male'),
  BaseSelectOption(name: 'زن', value: 'female'),
];

/// Browser rendering of a text node: runs of whitespace collapse to one
/// space and the ends are trimmed (the JS template literals contain
/// newlines + indentation).
String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

class Profile extends ConsumerStatefulWidget {
  const Profile({super.key});

  @override
  ConsumerState<Profile> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<Profile> {
  late Map<String, dynamic> _profile =
      Map<String, dynamic>.from(ref.read(userProvider).profile);
  late final TextEditingController _firstName =
      TextEditingController(text: _profile['firstName'] as String? ?? '');
  late final TextEditingController _lastName =
      TextEditingController(text: _profile['lastName'] as String? ?? '');
  bool _isPremium = false;

  @override
  void initState() {
    super.initState();
    isPremiumUser().then((value) {
      if (mounted) setState(() => _isPremium = value);
    });
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  bool _isChanged(Map<String, dynamic> stored) =>
      _profile['firstName'] != stored['firstName'] ||
      _profile['lastName'] != stored['lastName'] ||
      _profile['gender'] != stored['gender'] ||
      _profile['birthdate'] != stored['birthdate'];

  void _update(String key, Object? value) =>
      setState(() => _profile = {..._profile, key: value});

  void _submitProfileChange() =>
      ref.read(userProvider.notifier).setProfileData(Map.of(_profile));

  void _returnFromProfile() {
    if (_isChanged(ref.read(userProvider).profile)) _submitProfileChange();
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(RouteNames.tools);
    }
  }

  // ---- logout ----

  /// deleteDatabase('walletDB') + localStorage.clear(). The reload happens
  /// after the modal has closed (see [_handleLogout]).
  Future<void> _logout() async {
    await ref.read(databaseProvider).deleteAllData();
    await localStorage.clear();
  }

  Future<void> _handleLogout() async {
    final router = GoRouter.of(context);
    final loggedOut = await showConfirmationModal(
      context,
      title: 'آیا نسبت به خروج از برنامه اطمینان دارین؟',
      hint:
          'درصورتی که داده‌های خود را همگام سازی نکرده باشید، برای همیشه پاک خواهند شد!',
      confirmText: 'خروج',
      cancelText: 'نه! خارج نشو',
      variant: ConfirmationVariant.danger,
      onConfirm: _logout,
      extra: _SyncAndLogoutButton(onLogout: _logout),
    );
    if (loggedOut && mounted) reloadApp(ref, router);
  }

  // ---- delete data ----

  Future<void> _handleDeleteData() async {
    final isLoggedIn = ref.read(userProvider).isLoggedIn;
    final router = GoRouter.of(context);
    var openOtp = false;
    var deletedLocally = false;

    await showConfirmationModal(
      context,
      title:
          '⚠️شما در حال حذف تمامی داده‌های خود از جمله کیف پول‌ها، تراکنش‌ها و .. هستید.',
      hint: _collapse(
        'تمامی داده‌های شما از روی دستگاه ${isLoggedIn ? 'و همچنین از روی سرورهای پولاتو' : ''} برای همیشه پاک خواهند شد.\n'
        '${!isLoggedIn ? '\nدر صورتی که داده‌های خود را در سرورهای پولاتو ذخیره کرده‌اید و میخواهید آنها را نیز حذف کنید، لطفا ابتدا وارد شوید.' : ''}',
      ),
      confirmText: !isLoggedIn ? 'حذف کن' : 'تایید',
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

    if (!mounted) return;
    if (openOtp) {
      final phone = ref.read(userProvider).get<String>('phone') ?? '';
      await router.pushNamed(RouteNames.resetDataOtp, queryParameters: {
        'title': _collapse(
            'برای نهایی سازی حذف داده‌ها از روی سرورهای پولاتو، کد تایید ارسال\n    شده به شماره $phone را وارد کنید.'),
      });
    } else if (deletedLocally) {
      // userStore.deleteLocalData() ended with window.location.reload()
      reloadApp(ref, router, location: '/tools');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final changed = _isChanged(user.profile);
    final gender = _profile['gender'] as String?;
    final birthdate = _profile['birthdate'] as String?;

    BaseSelectOption<String>? selectedGender;
    for (final o in kGenderTypes) {
      if (o.value == gender) selectedGender = o;
    }

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'پروفایل',
            vertical: true,
            onReturn: _returnFromProfile,
            appendCorner: changed
                ? GestureDetector(
                    onTap: _submitProfileChange,
                    child: Text(
                      'ثبت تغییرات',
                      style: PoolatoTypography.caption
                          .copyWith(color: const Color(0xFFFAFAFA)),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior: const _NoScrollbar(),
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kMaxWidth),
                    child: Padding(
                      padding: EdgeInsets.all(space(4)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _gap([
                          _firstInfo(p, gender),
                          _secondInfo(p, user, birthdate, selectedGender),
                          if (user.isLoggedIn) ...[
                            _action(p, 'lock', 'تغییر کلمه عبور', p.primary,
                                () => context.push('/change-password')),
                            _action(p, 'logout', 'خروج', p.error,
                                _handleLogout),
                          ] else
                            _action(p, 'login', 'ورود / ثبت نام', p.primary,
                                () => context.push('/login')),
                          _action(p, 'trash-bin', 'پاک کردن داده‌ها', p.error,
                              _handleDeleteData),
                        ], space(4)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _gap(List<Widget> children, double gap) => [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ];

  BoxDecoration _box(PoolatoColors p) => BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.r3x),
      );

  Widget _firstInfo(PoolatoColors p, String? gender) {
    Widget input(String label, TextEditingController c, String key) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label,
                style:
                    PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
            TextField(
              controller: c,
              onChanged: (v) => _update(key, v),
              style:
                  PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10),
              cursorColor: p.primary,
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ],
        );

    return Container(
      decoration: _box(p),
      padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
      child: Row(
        children: [
          ProfileAvatar(gender: gender ?? 'male', isPremium: _isPremium),
          SizedBox(width: space(6)),
          Expanded(
            child: Column(
              children: [
                input('نام', _firstName, 'firstName'),
                Container(
                  height: 1,
                  margin: EdgeInsets.symmetric(vertical: space(2)),
                  color: p.border10,
                ),
                input('نام خانوادگی', _lastName, 'lastName'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _secondInfo(PoolatoColors p, UserState user, String? birthdate,
      BaseSelectOption<String>? selectedGender) {
    final style = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10);

    Widget row(String label, Widget value, {bool border = true}) => Container(
          padding: EdgeInsets.all(space(4)),
          decoration: border
              ? BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.border10)))
              : null,
          child: DefaultTextStyle(
            style: style,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label, style: style.copyWith(color: p.textOnMain30)),
                SizedBox(width: space(2)),
                Flexible(child: value),
              ],
            ),
          ),
        );

    return Container(
      decoration: _box(p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(
            'شماره همراه',
            Text(
              user.isLoggedIn
                  ? (user.get<String>('phone') ?? '')
                  : 'لطفا وارد شوید',
              style: style.copyWith(color: p.textOnMain30),
            ),
          ),
          BaseExpansion(
            // JS `profile.birthdate || 'انتخاب نشده'` (the default is '')
            header: row(
              'تاریخ تولد',
              Text((birthdate == null || birthdate.isEmpty)
                  ? 'انتخاب نشده'
                  : birthdate),
            ),
            contentBelow: ColoredBox(
              color: p.background,
              child: DatePicker(
                value: birthdate,
                onChanged: (v) => _update('birthdate', v),
              ),
            ),
          ),
          row(
            'جنسیت',
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: BaseSelect<String>(
                options: kGenderTypes,
                value: selectedGender,
                label: 'انتخاب نشده',
                textStyle: PoolatoTypography.bodyMedium,
                onChanged: (o) => _update('gender', o.value),
              ),
            ),
            border: false,
          ),
        ],
      ),
    );
  }

  Widget _action(PoolatoColors p, String icon, String label, Color color,
      VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        decoration: _box(p),
        padding: EdgeInsets.all(space(4)),
        child: Row(
          children: [
            BaseIcon(icon, size: 24, color: color),
            SizedBox(width: space(4)),
            Text(label,
                style: PoolatoTypography.bodyLarge.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

/// `<base-button is-block class="confirmation-btn" @click="syncAndLogout">`
/// inside the logout confirmation modal (margin-top space(4)).
class _SyncAndLogoutButton extends StatefulWidget {
  const _SyncAndLogoutButton({required this.onLogout});

  final Future<void> Function() onLogout;

  @override
  State<_SyncAndLogoutButton> createState() => _SyncAndLogoutButtonState();
}

class _SyncAndLogoutButtonState extends State<_SyncAndLogoutButton> {
  bool _isLoading = false;

  Future<void> _syncAndLogout() async {
    final navigator = Navigator.of(context);
    setState(() => _isLoading = true);
    // Logging out deletes the local data, so it waits for a complete sync:
    // initialSync never throws, it resolves false when a step failed
    final isSyncComplete = await initialSync();
    if (!isSyncComplete) {
      if (mounted) setState(() => _isLoading = false);
      toast.error(
        'همگام‌سازی کامل نشد و خروج انجام نشد. اتصال اینترنت را بررسی و دوباره تلاش کنید.',
      );
      return;
    }
    await widget.onLogout();
    // close the modal as "confirmed" so the profile reloads the app
    if (navigator.canPop()) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: space(4)),
        child: BaseButton(
          isBlock: true,
          isLoading: _isLoading,
          onPressed: _syncAndLogout,
          child: const Text('همگام سازی و خروج'),
        ),
      );
}

class _NoScrollbar extends ScrollBehavior {
  const _NoScrollbar();

  @override
  Widget buildScrollbar(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
