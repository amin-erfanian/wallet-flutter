// Port of import.meta.env (VITE_APP_MODE / VITE_APP_PROVIDER) and
// constants/common/base/base-urls.constants.js.
// Values come from `--dart-define-from-file=env/<flavor>.env`.
class Env {
  static const String appMode = String.fromEnvironment('APP_MODE', defaultValue: 'prod');
  static const String appProvider =
      String.fromEnvironment('APP_PROVIDER', defaultValue: 'zarinpal');
  static const String backupSecret = String.fromEnvironment('BACKUP_SECRET');

  static const Map<String, String> _baseUrlMapper = {
    // The Vite dev proxy rewrote /api -> '' on localhost:3000.
    'dev': 'http://10.0.2.2:3000',
    'prod': 'https://app.poolato-co.ir/api',
    'test': 'https://test.poolato-co.ir/api',
  };

  static String get baseUrl => _baseUrlMapper[appMode] ?? _baseUrlMapper['prod']!;
}
