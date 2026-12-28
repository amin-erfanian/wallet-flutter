// Port of views/tools/account/account.vue (1.25; with edit-profile and
// change-password it replaces components/view-component/tools/profile).
// The profile row (opens edit-profile), the Plus card, change password
// (logged in), support and the website pages, the version, then logout
// (logged in) or login.
//
// Logout: confirmation modal (+ "همگام سازی و خروج" = initialSync first; an
// incomplete sync cancels the logout with a toast), then deleteDatabase +
// localStorage.clear() + reload, so the intro shows again. Deleting the data
// moved to the settings page (delete-data.vue).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/shared/plus_card.dart';
import '../../../config/app_info.dart';
import '../../../index_db/database_provider.dart';
import '../../../modules/legacy_import/legacy_import.dart';
import '../../../modules/storage_manager/local_storage.dart';
import '../../../plugins/toast/toast.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../sync_service/sync_service.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/reload_app.dart';
import 'account_avatar.dart';

/// `[firstName, lastName].filter(Boolean).join(' ') || 'نام و نام خانوادگی'`
String accountFullName(Map<String, dynamic> profile) {
  final parts = [
    for (final key in ['firstName', 'lastName'])
      if (profile[key] is String && (profile[key] as String).isNotEmpty) profile[key] as String,
  ];
  return parts.isEmpty ? 'نام و نام خانوادگی' : parts.join(' ');
}

class AccountView extends ConsumerStatefulWidget {
  const AccountView({super.key});

  @override
  ConsumerState<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends ConsumerState<AccountView> {
  // the pages on the website open in the browser
  Future<void> _openWebsite(String path) =>
      launchUrl(Uri.parse('https://poolato-co.ir$path'), mode: LaunchMode.externalApplication);

  /// deleteDatabase('walletDB') + localStorage.clear(). The reload happens
  /// after the modal has closed (see [_handleLogout]).
  Future<void> _logout() async {
    await ref.read(databaseProvider).deleteAllData();
    await localStorage.clear();
    // also what the old (Vue) version left on the device
    await const LegacyImport().clear();
  }

  Future<void> _handleLogout() async {
    final router = GoRouter.of(context);
    final loggedOut = await showConfirmationModal(
      context,
      title: 'آیا نسبت به خروج از برنامه اطمینان دارین؟',
      hint: 'درصورتی که داده‌های خود را همگام سازی نکرده باشید، برای همیشه پاک خواهند شد!',
      confirmText: 'خروج',
      cancelText: 'نه! خارج نشو',
      variant: ConfirmationVariant.danger,
      onConfirm: _logout,
      extra: _SyncAndLogoutButton(onLogout: _logout),
    );
    if (loggedOut && mounted) reloadApp(ref, router);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final profile = user.profile;
    final isLoggedIn = user.isLoggedIn;

    final List<({String key, String icon, String title, VoidCallback onTap})> infoRows = [
      (key: 'support', icon: 'headphones.outline', title: 'ارتباط با ما', onTap: () => context.pushNamed(RouteNames.support)),
      (key: 'terms', icon: 'document-text.outline', title: 'قوانین و شرایط', onTap: () => _openWebsite('/terms')),
      (key: 'privacy', icon: 'shield-user.outline', title: 'حفظ حریم خصوصی', onTap: () => _openWebsite('/privacy')),
      (key: 'about', icon: 'info-circle.outline', title: 'درباره پولاتو', onTap: () => _openWebsite('/about-us')),
    ];

    Widget section(String text) => Padding(
          padding: EdgeInsets.fromLTRB(space(1), space(3), space(1), 0),
          child: Text(text, style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, color: p.onSurfaceVariant)),
        );

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'حساب کاربری', returnPath: '/tools'),
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kMaxWidth),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(8)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _gap([
                          _profileRow(p, profile, isLoggedIn, user.get<String>('phone') ?? ''),
                          Padding(padding: EdgeInsets.only(top: space(1)), child: const PlusCard()),
                          if (isLoggedIn) ...[
                            section('امنیت حساب'),
                            AccountRow(
                              key: const ValueKey('account-change-password'),
                              icon: 'key.outline',
                              title: 'تغییر رمز عبور',
                              onTap: () => context.pushNamed(RouteNames.changePassword),
                            ),
                          ],
                          section('پشتیبانی و اطلاعات'),
                          for (final row in infoRows)
                            AccountRow(key: ValueKey('account-${row.key}'), icon: row.icon, title: row.title, onTap: row.onTap),
                          AccountRow(
                            icon: 'mobile.outline',
                            title: 'نسخه برنامه',
                            trailing: Text(
                              appVersion,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(fontFamily: kFontFamily, fontSize: 13, color: p.onSurfaceVariant),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.only(top: space(4)),
                            child: isLoggedIn
                                ? AccountRow(
                                    key: const ValueKey('account-logout'),
                                    icon: 'logout',
                                    title: 'خروج از حساب کاربری',
                                    danger: true,
                                    onTap: _handleLogout,
                                  )
                                : AccountRow(
                                    key: const ValueKey('account-login'),
                                    icon: 'login',
                                    title: 'ورود / ثبت نام',
                                    onTap: () => context.push('/login'),
                                  ),
                          ),
                        ], space(2)),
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

  Widget _profileRow(PoolatoColors p, Map<String, dynamic> profile, bool isLoggedIn, String phone) {
    return Semantics(
      button: true,
      label: 'ویرایش پروفایل',
      child: GestureDetector(
        key: const ValueKey('account-profile'),
        behavior: HitTestBehavior.opaque,
        onTap: () => context.pushNamed(RouteNames.editProfile),
        child: Container(
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: Row(
            children: [
              AccountAvatar(firstName: profile['firstName'] as String?, lastName: profile['lastName'] as String?),
              SizedBox(width: space(3.5)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      accountFullName(profile),
                      style: TextStyle(
                        fontFamily: kFontFamily,
                        fontSize: 16,
                        height: 24 / 16,
                        fontWeight: FontWeight.w700,
                        color: p.onSurface,
                      ),
                    ),
                    // direction: ltr; text-align: right
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        isLoggedIn ? phone : 'وارد حساب کاربری نشده‌اید',
                        textDirection: isLoggedIn ? TextDirection.ltr : null,
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 18 / 12, color: p.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space(3.5)),
              Text('ویرایش', style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, color: p['on-primary-container'])),
              const SizedBox(width: 2),
              BaseIcon('chevron-left', size: 18, color: p['on-primary-container']),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.account__row`: a 56px tall rounded row with a primary icon, the title and
/// a chevron (or [trailing]). [danger] = the logout row. Without [onTap] it is
/// the static version row.
class AccountRow extends StatelessWidget {
  const AccountRow({super.key, required this.icon, required this.title, this.onTap, this.trailing, this.danger = false});

  final String icon;
  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textColor = danger ? p.error : p.onSurface;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.symmetric(horizontal: space(4)),
      decoration: BoxDecoration(
        color: danger ? p['error-container'] : p.surfaceContainer,
        borderRadius: BorderRadius.circular(space(4)),
      ),
      child: Row(
        children: [
          BaseIcon(icon, size: 22, color: danger ? p.error : p.primary),
          SizedBox(width: space(3)),
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: textColor),
            ),
          ),
          if (trailing != null) ...[SizedBox(width: space(3)), trailing!]
          else if (onTap != null && !danger) ...[
            SizedBox(width: space(3)),
            BaseIcon('chevron-left', size: 18, color: p.onSurfaceVariant),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row),
    );
  }
}

/// `<BaseButton is-block class="account__sync-logout" @click="syncAndLogout">`
/// inside the logout confirmation modal (margin-top space(2): below the
/// modal's own buttons, as far from them as they are apart).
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
    // close the modal as "confirmed" so the account page reloads the app
    if (navigator.canPop()) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: space(2)),
        child: BaseButton(
          key: const ValueKey('account-sync-logout'),
          isBlock: true,
          isLoading: _isLoading,
          onPressed: _syncAndLogout,
          child: const Text('همگام سازی و خروج'),
        ),
      );
}
