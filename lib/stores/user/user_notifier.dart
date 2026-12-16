// Port of stores/user/actions.js (+ getters.js). One Pinia store = one Notifier.
import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/tools_tiles.dart';
import '../../index_db/database_provider.dart';
import '../../libs/http.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../services/user_service.dart' as user_service;
import 'user_state.dart';

final userProvider = NotifierProvider<UserNotifier, UserState>(UserNotifier.new);

/// getters.currentTheme
final currentThemeProvider = Provider<String>((ref) => ref.watch(userProvider).currentTheme);

Map<String, dynamic> _decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length < 2) return {};
  return jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map<String, dynamic>;
}

class UserNotifier extends Notifier<UserState> {
  @override
  UserState build() {
    final s = UserState.load();
    return s.copyWith({'isDarkTheme': _resolveDark(s.theme)});
  }

  void _set(Map<String, dynamic> patch) {
    state = state.copyWith(patch);
    state.persist();
  }

  /// $patch for nested keys (e.g. reminders, banners).
  void patch(Map<String, dynamic> patch) => _set(patch);

  String _errorMessage(Object error) => error is HttpError ? error.message : error.toString();

  /// The signup form, kept to resend the code (the server needs the password
  /// again). Only in memory: the store state is persisted, so a restart drops it.
  static Map<String, dynamic>? _pendingSignup;

  Future<void> signup(Map<String, dynamic> userData) async {
    _set({'phone': userData['phone']});
    try {
      await user_service.signup(userData);
      _pendingSignup = userData;
    } catch (error) {
      toast.error(_errorMessage(error));
      rethrow;
    }
  }

  /// false when the signup form is gone (app restarted) and has to be filled again
  Future<bool> resendSignupCode() async {
    final pending = _pendingSignup;
    if (pending == null || pending['phone'] != state.data['phone']) return false;
    await signup(pending);
    return true;
  }

  Future<void> forgetPassword(String phone) async {
    _set({'phone': phone});
    try {
      await user_service.forgetPassword(phone);
    } catch (error) {
      toast.error(_errorMessage(error));
      rethrow;
    }
  }

  Future<void> resetPassword(Map<String, dynamic> userData) async {
    try {
      await user_service.resetPassword(userData);
      toast.success('رمز عبور با موفقیت تغییر یافت.');
    } catch (error) {
      toast.error(_errorMessage(error));
      rethrow;
    }
  }

  Future<void> phoneVerification(String otpCode) async {
    try {
      final res = await user_service.phoneVerification({'code': otpCode, 'phone': state.data['phone']});
      final premiumToken = res['premiumToken'];
      if (premiumToken != null) {
        localStorage.setItem('premium-token', premiumToken);
        _set({'showSignupGiftModal': true});
      }
      localStorage.setItem('token', res['token']);
      _set({'isLoggedIn': true, 'profile': res['profile']});
      _pendingSignup = null;
      setTokenInfo();
    } catch (error) {
      toast.error(_errorMessage(error));
      rethrow;
    }
  }

  Future<void> login(Map<String, dynamic> userData) async {
    final res = await user_service.login(userData);
    localStorage.setItem('token', res['token']);
    if (res['premiumToken'] != null) localStorage.setItem('premium-token', res['premiumToken']);
    _set({'isLoggedIn': true, 'pendingInitialSync': true, 'profile': res['profile']});
    setTokenInfo();
  }

  void resetLoginData() {
    _pendingSignup = null;
    localStorage.removeItem('token');
    _set({'id': '', 'phone': '', 'isLoggedIn': false, 'pendingInitialSync': false});
  }

  void setPendingInitialSync(bool value) => _set({'pendingInitialSync': value});

  void setBiometricEnabled(bool value) => _set({'biometricEnabled': value});

  Future<void> deleteUserServerData() async {
    try {
      await user_service.deleteUserServerData();
    } catch (error) {
      toast.error('حذف داده‌ها با خطا مواجه شد. مجددا تلاش کنید.');
      rethrow;
    }
  }

  Future<void> confirmDeleteUserServerData(Map<String, dynamic> data) async {
    try {
      await user_service.confirmDeleteUserServerData(data);
      await deleteLocalData();
      toast.success('همگی داده‌ها با موفقیت حذف شدند.');
    } catch (error) {
      toast.error('حذف داده‌ها با خطا مواجه شد. مجددا تلاش کنید.');
      rethrow;
    }
  }

  /// deleteDatabase('walletDB') + clear defaults. The JS reloaded the page;
  /// callers restart the app state with `ref.invalidate` on the data providers.
  Future<void> deleteLocalData() async {
    await ref.read(databaseProvider).deleteAllData();
    for (final key in ['assets', 'budgets', 'category', 'loan', 'resource', 'transaction']) {
      localStorage.removeItem(key);
    }
    _set({'resource': null, 'expense': null, 'income': null});
  }

  void setProfileData(Map<String, dynamic> profileData) => _set({'profile': profileData});

  Future<void> updateProfile() async {
    await user_service.updateProfile(state.profile);
  }

  void setTokenInfo() {
    final token = localStorage.getItem('token');
    if (!LocalStorage.isValidToken(token)) return;
    final payload = _decodeJwtPayload(token!);
    _set({'id': payload['_id'] ?? '', 'phone': payload['phone'] ?? ''});
  }

  // ---- theme ----

  bool _resolveDark(String theme) {
    if (theme == 'system') {
      return SchedulerBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    }
    return theme == 'dark';
  }

  void setTheme(String theme) {
    localStorage.setItem('theme', theme);
    _set({'theme': theme});
    applyTheme();
  }

  void setPalette(String palette) {
    localStorage.setItem('palette', palette);
    _set({'palette': palette});
    applyTheme();
  }

  /// Also called when the system brightness changes.
  void applyTheme() {
    final isDark = _resolveDark(state.theme);
    _set({'isDarkTheme': isDark});
    // Icon colors of the status bar and the navigation bar. The bars
    // themselves are transparent: the page draws behind them (edge-to-edge,
    // set in main.dart) and pads itself by the insets.
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    ));
  }

  void setDefaults(String key, Object? value) => _set({key: value});

  void setCurrency(Map<String, dynamic> currency) {
    localStorage.setItem('currency', jsonEncode(currency));
    _set({'currency': currency});
  }

  void setQuickAccessTools(List<String> keys) {
    final unique = keys.toSet().take(MAX_QUICK_ACCESS_ITEMS).toList();
    final value = unique.isNotEmpty ? unique : List<String>.from(DEFAULT_QUICK_ACCESS_TILE_KEYS);
    localStorage.setItem('quickAccessTools', jsonEncode(value));
    _set({'quickAccessTools': value});
  }

  Future<void> changePassword(Map<String, dynamic> userData) async {
    try {
      await user_service.changePassword(userData);
      toast.success('رمز عبور با موفقیت تغییر یافت.');
    } catch (error) {
      toast.error(_errorMessage(error));
      rethrow;
    }
  }

  Future<void> sendTicket(Map<String, dynamic> ticketData) async {
    try {
      await user_service.sendTicket(ticketData);
      toast.success('پیام شما با موفقیت ارسال شد.');
    } catch (error) {
      toast.error(_errorMessage(error));
    }
  }

  void setSeenIntro(bool value) => _set({'hasSeenIntro': value});

  Map<String, dynamic> _reminders() =>
      jsonDecode(jsonEncode(state.data['reminders'])) as Map<String, dynamic>;

  void _setReminder(String type, {bool? enabled, Map<String, dynamic>? time}) {
    final reminders = _reminders();
    final prefix = type == 'daily' ? 'dailyReminder' : 'installmentReminder';
    if (enabled != null) {
      reminders[type]['enabled'] = enabled;
      localStorage.setItem('${prefix}Enabled', jsonEncode(enabled));
    }
    if (time != null) {
      reminders[type]['time'] = time;
      localStorage.setItem('${prefix}Time', jsonEncode(time));
    }
    _set({'reminders': reminders});
  }

  void setDailyReminder(bool enabled, [Map<String, dynamic>? time]) => _setReminder('daily', enabled: enabled, time: time);
  void setDailyReminderTime(Map<String, dynamic> time) => _setReminder('daily', time: time);
  void setInstallmentReminder(bool enabled, [Map<String, dynamic>? time]) =>
      _setReminder('installment', enabled: enabled, time: time);
  void setInstallmentReminderTime(Map<String, dynamic> time) => _setReminder('installment', time: time);

  void setShowTransactionRemainingBalance(bool value) => _set({'showTransactionRemainingBalance': value});
  void setPullToRefreshEnabled(bool value) => _set({'pullToRefreshEnabled': value});
  void setAutoSyncEnabled(bool value) => _set({'autoSyncEnabled': value});

  void setSyncActivation(bool value) {
    // Turning the master sync switch off also disables its sub-toggles.
    _set({
      'syncActivation': value,
      if (!value) 'pullToRefreshEnabled': false,
      if (!value) 'autoSyncEnabled': false,
    });
  }

  // ---- passcode (lock screen ON per the migration decision) ----
  void setPasscode(String? passcode) => _set({'passcode': passcode});
}
