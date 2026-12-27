// Port of stores/application (state, actions). Platform getters (isTWA/isPWA/...)
// are web-only concepts and are not needed in the Android app.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_info.dart';
import '../../index_db/simple_stores.dart';
import '../../services/application_service.dart' as app_service;

class ApplicationState {
  const ApplicationState({this.currencies = const [], this.isAppUnlocked = false, this.dismissedVersion});
  final List<Map<String, dynamic>> currencies;
  final bool isAppUnlocked;
  final String? dismissedVersion;

  ApplicationState copyWith({List<Map<String, dynamic>>? currencies, bool? isAppUnlocked, String? dismissedVersion}) =>
      ApplicationState(
        currencies: currencies ?? this.currencies,
        isAppUnlocked: isAppUnlocked ?? this.isAppUnlocked,
        dismissedVersion: dismissedVersion ?? this.dismissedVersion,
      );
}

class UpdateInfo {
  const UpdateInfo({required this.hasUpdate, required this.isCritical, required this.currentVersion, this.releaseVersion});
  final bool hasUpdate;
  final bool isCritical;
  final String currentVersion;
  final String? releaseVersion;
}

final applicationProvider = NotifierProvider<ApplicationNotifier, ApplicationState>(ApplicationNotifier.new);

class ApplicationNotifier extends Notifier<ApplicationState> {
  @override
  ApplicationState build() => const ApplicationState();

  set isAppUnlocked(bool value) => state = state.copyWith(isAppUnlocked: value);

  Future<dynamic> getAppInfo() async {
    try {
      return await app_service.getAppInfo();
    } catch (_) {
      return null; // no internet connection
    }
  }

  Future<UpdateInfo> hasUpdate() async {
    final response = await getAppInfo();
    final releaseVersion = response is Map ? response['version'] as String? : null;
    final isCritical = response is Map && response['isCritical'] == true;
    if (releaseVersion == null) {
      return const UpdateInfo(hasUpdate: false, isCritical: false, currentVersion: appVersion);
    }
    List<int> parse(String v) => v.split('.').map((p) => int.tryParse(p) ?? 0).toList()..addAll([0, 0, 0]);
    final latest = parse(releaseVersion);
    final current = parse(appVersion);
    var newer = false;
    for (var i = 0; i < 3; i++) {
      if (latest[i] != current[i]) {
        newer = latest[i] > current[i];
        break;
      }
    }
    return UpdateInfo(hasUpdate: newer, isCritical: isCritical, currentVersion: appVersion, releaseVersion: releaseVersion);
  }

  void setDismissedVersion(String version) => state = state.copyWith(dismissedVersion: version);

  Future<void> getUpdatedCurrencies({bool showErrorNotification = true}) async {
    List<Map<String, dynamic>> updated = [];
    try {
      final list = await app_service.getUpdatedCurrencies(showErrorNotification: showErrorNotification);
      updated = [for (final c in (list as List)) Map<String, dynamic>.from(c as Map)];
      for (final item in updated) {
        await idbPutCurrency(item);
      }
    } catch (_) {
      updated = await idbGetCurrenciesList();
    } finally {
      if (ref.mounted) state = state.copyWith(currencies: updated);
    }
  }
}
