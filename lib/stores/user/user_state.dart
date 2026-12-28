// Port of stores/user/state.js. Serialised exactly like pinia-persistedstate did
// (localStorage key 'user' = JSON of the whole state), so a legacy blob loads as-is.
import 'dart:convert';

import '../../constants/currencies.dart';
import '../../constants/tools_tiles.dart';
import '../../constants/widgets.dart';
import '../../modules/storage_manager/local_storage.dart';

Map<String, dynamic> _defaultToman() =>
    Map<String, dynamic>.from(currencies.firstWhere((c) => c['name'] == 'تومان'));

dynamic _readJson(String key) {
  try {
    final raw = localStorage.getItem(key);
    return raw == null ? null : jsonDecode(raw);
  } catch (_) {
    return null;
  }
}

class UserState {
  UserState(this.data);

  /// The raw state object (same keys as the Pinia store).
  final Map<String, dynamic> data;

  factory UserState.initial() {
    final storedQuickAccessTools = _readJson('quickAccessTools');
    final storedCurrency = _readJson('currency');
    final dailyTime = _readJson('dailyReminderTime') ?? {'hour': 19, 'minute': 0};
    final installmentTime = _readJson('installmentReminderTime') ?? {'hour': 9, 'minute': 0};
    return UserState({
      'id': '',
      'phone': '',
      'profile': {
        'firstName': 'نام',
        'lastName': '',
        'premiumRemainingDays': 1,
        'birthdate': '',
        'gender': 'male',
      },
      'widgets': INITIAL_ACTIVE_WIDGETS.map((w) => Map<String, dynamic>.from(w)).toList(),
      'theme': localStorage.getItem('theme') ?? 'system',
      'palette': localStorage.getItem('palette') ?? 'spring',
      'isDarkTheme': false,
      'quickAccessTools': storedQuickAccessTools is List && storedQuickAccessTools.isNotEmpty
          ? storedQuickAccessTools
          : List<String>.from(DEFAULT_QUICK_ACCESS_TILE_KEYS),
      'resource': null,
      'expense': null,
      'income': null,
      'currency': storedCurrency ?? _defaultToman(),
      'isLoggedIn': LocalStorage.isValidToken(localStorage.getItem('token')),
      // Set on login until the first sync completes; the app stays behind the
      // initial sync overlay meanwhile
      'pendingInitialSync': false,
      'hasSeenIntro': false,
      'showTransactionRemainingBalance': true,
      'syncActivation': true,
      'pullToRefreshEnabled': true,
      'autoSyncEnabled': false,
      // the old notification toggles, only read to turn them into reminders
      // (see the reminder store)
      'reminders': {
        'daily': {'enabled': _readJson('dailyReminderEnabled') ?? false, 'time': dailyTime},
        'installment': {'enabled': _readJson('installmentReminderEnabled') ?? false, 'time': installmentTime},
      },
      'showSignupGiftModal': false,
      'seenGiftModal': false,
      'hasCompletedAssetSelection': false,
      'passcode': null,
      'biometricEnabled': false,
      'banners': {'premiumFinishingDismissed': false, 'iphoneSupportDismissed': false},
    });
  }

  /// initial state overlaid with the persisted blob (pinia hydration).
  factory UserState.load() {
    final initial = UserState.initial();
    final persisted = _readJson('user');
    if (persisted is Map) {
      return UserState({...initial.data, ...Map<String, dynamic>.from(persisted)});
    }
    return initial;
  }

  void persist() => localStorage.setItem('user', jsonEncode(data));

  UserState copyWith(Map<String, dynamic> patch) => UserState({...data, ...patch});

  T? get<T>(String key) => data[key] as T?;
  String get theme => data['theme'] as String? ?? 'system';
  String get palette => data['palette'] as String? ?? 'spring';
  bool get isDarkTheme => data['isDarkTheme'] == true;
  bool get isLoggedIn => data['isLoggedIn'] == true;
  bool get hasSeenIntro => data['hasSeenIntro'] == true;
  String? get passcode => data['passcode'] as String?;
  bool get biometricEnabled => data['biometricEnabled'] == true;
  bool get pendingInitialSync => data['pendingInitialSync'] == true;
  Map<String, dynamic> get profile => Map<String, dynamic>.from(data['profile'] as Map? ?? {});
  Map<String, dynamic> get currency => Map<String, dynamic>.from(data['currency'] as Map? ?? _defaultToman());

  /// getters.js currentTheme
  String get currentTheme => isDarkTheme ? 'dark' : 'light';
}
