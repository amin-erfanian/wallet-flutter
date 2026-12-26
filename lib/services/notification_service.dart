// Port of services/notification.service.js for Android, on
// flutter_local_notifications (Capacitor LocalNotifications there). Local
// notifications only: the web push half (subscribeToWebPush) is the PWA's.
// Titles and bodies get a right-to-left mark first; extras travel as the
// JSON payload. A tap opens the item's page through [onRoute].
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../utilities/error_reporter.dart';

/// A pending local notification (getPending), with its extras.
class PendingNotification {
  const PendingNotification({required this.id, this.title, this.body, this.extra = const {}});
  final int id;
  final String? title;
  final String? body;
  final Map<String, dynamic> extra;
}

/// One notification of a batch: { id (number), title, body, at, extra }.
class ScheduledNotification {
  const ScheduledNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    this.extra = const {},
  });
  final int id;
  final String title;
  final String body;
  final DateTime at;
  final Map<String, dynamic> extra;
}

const String _smallIcon = 'ic_stat_notification';
const Color _iconColor = Color(0xFF4CAF50);

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  /// Capacitor.isNativePlatform(): the Android app (false in tests and on
  /// the desktop, where nothing is scheduled).
  static bool? debugIsNative;
  bool get isNative => debugIsNative ?? (!kIsWeb && Platform.isAndroid);

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void>? _initializing;

  /// Opens a page of the app (router.push), set by app.dart.
  static void Function(String route)? onRoute;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  String _ensureRtl(String? text) => text == null || text.isEmpty ? (text ?? '') : '‏$text';

  // Convert string ID to numeric ID for Capacitor compatibility
  int _convertToNumericId(Object? id) {
    if (id is String) {
      var hash = 0;
      for (final unit in id.codeUnits) {
        hash = ((hash << 5) - hash + unit).toSigned(32);
        hash = hash & 0x7fffffff; // Keep within 32-bit signed int range
      }
      return hash;
    }
    if (id is int && id != 0) return id;
    return DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
  }

  NotificationDetails get _details => const NotificationDetails(
        android: AndroidNotificationDetails(
          'default',
          'Default',
          icon: _smallIcon,
          color: _iconColor,
          importance: Importance.high,
          priority: Priority.high,
        ),
      );

  Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    if (isNative) {
      try {
        tz_data.initializeTimeZones();
        try {
          final zone = await FlutterTimezone.getLocalTimezone();
          tz.setLocalLocation(tz.getLocation(zone.identifier));
        } catch (_) {
          tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
        }
        await _plugin.initialize(
          settings: const InitializationSettings(android: AndroidInitializationSettings(_smallIcon)),
          onDidReceiveNotificationResponse: (response) => handleNotificationAction(response.payload),
        );
        // opened by tapping a notification while the app was closed
        final launch = await _plugin.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp == true) {
          final payload = launch!.notificationResponse?.payload;
          Future<void>.delayed(const Duration(milliseconds: 500), () => handleNotificationAction(payload));
        }
      } catch (error, stack) {
        reportError(error,
            stackTrace: stack, context: {'where': '[NotificationService] Failed to load LocalNotifications plugin'});
      }
    }
    _initialized = true;
  }

  Map<String, dynamic> _decode(String? payload) {
    if (payload == null || payload.isEmpty) return const {};
    try {
      final value = jsonDecode(payload);
      return value is Map ? Map<String, dynamic>.from(value) : const {};
    } catch (_) {
      return const {};
    }
  }

  void handleNotificationAction(String? payload) {
    final extra = _decode(payload);
    if (extra.isEmpty) return;
    final route = onRoute;
    if (route == null) return;

    switch (extra['type']) {
      case 'budget':
        route('/budget');
      case 'debt':
        if (extra['debtId'] != null) route('/debt/${extra['debtId']}');
      case 'loan':
        if (extra['loanId'] != null) route('/tools/loan/${extra['loanId']}');
      case 'transaction-reminder':
        route('/add-transaction');
      case 'daily-reminder':
        route('/');
      default:
        if (extra['route'] is String) route(extra['route'] as String);
    }
  }

  /// Asks for the "Alarms & reminders" permission (Android 12+) when it's
  /// missing; true when exact alarms can be set.
  Future<bool> requestExactAlarmPermission() async {
    if (!isNative) return true;
    try {
      final canSchedule = await _android?.canScheduleExactNotifications() ?? true;
      if (canSchedule) return true;
      // Opens the settings for the user to grant the permission
      await _android?.requestExactAlarmsPermission();
      return false;
    } catch (_) {
      // Don't fail - notifications will still work with delays on Android 12+
      return true;
    }
  }

  Future<bool> requestPermissions() async {
    await initialize();
    if (!isNative) return false;
    try {
      if (await areNotificationsEnabled()) {
        // Request exact alarm permission for Android 12+ (API 31+)
        await requestExactAlarmPermission();
        return true;
      }
      final granted = await _android?.requestNotificationsPermission() ?? false;
      if (granted) await requestExactAlarmPermission();
      return granted;
    } catch (error, stack) {
      reportError(error,
          stackTrace: stack, context: {'where': '[NotificationService] Failed to request native permissions'});
      return false;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    await initialize();
    if (!isNative) return false;
    try {
      return await _android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 'granted', 'denied' (refused for good: only the settings can turn it
  /// on), 'prompt', or 'unsupported' off Android.
  Future<String> getPermissionStatus() async {
    await initialize();
    if (!isNative) return 'unsupported';
    try {
      final status = await Permission.notification.status;
      if (status.isGranted) return 'granted';
      if (status.isPermanentlyDenied || status.isRestricted) return 'denied';
      return 'prompt';
    } catch (_) {
      return await areNotificationsEnabled() ? 'granted' : 'prompt';
    }
  }

  // exact while idle when allowed, else as close as Android lets it
  Future<AndroidScheduleMode> _scheduleMode() async {
    try {
      final exact = await _android?.canScheduleExactNotifications() ?? false;
      return exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
  }

  /// Every day at [hour]:[minute] (scheduleRecurringNotification).
  Future<({bool success, int? id})> scheduleRecurringNotification({
    required Object id,
    required String title,
    required String body,
    int hour = 9,
    int minute = 0,
    Map<String, dynamic> extra = const {},
  }) async {
    await initialize();
    if (!isNative) return (success: false, id: null);
    final hasPermission = await requestPermissions();
    if (!hasPermission) throw StateError('Notification permission not granted');

    final notificationId = _convertToNumericId(id);
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));

    await _plugin.zonedSchedule(
      id: notificationId,
      title: _ensureRtl(title),
      body: _ensureRtl(body),
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: await _scheduleMode(),
      matchDateTimeComponents: DateTimeComponents.time,
      payload: jsonEncode(extra),
    );
    return (success: true, id: notificationId);
  }

  /// A notification shown right away.
  Future<void> showNotification({required String title, required String body, Map<String, dynamic> extra = const {}}) async {
    await initialize();
    if (!isNative) return;
    final hasPermission = await requestPermissions();
    if (!hasPermission) throw StateError('Notification permission not granted');
    await _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      title: _ensureRtl(title),
      body: _ensureRtl(body),
      notificationDetails: _details,
      payload: jsonEncode(extra),
    );
  }

  Future<List<PendingNotification>> getPendingNotifications() async {
    await initialize();
    if (!isNative) return const [];
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return [
        for (final n in pending) PendingNotification(id: n.id, title: n.title, body: n.body, extra: _decode(n.payload)),
      ];
    } catch (error, stack) {
      reportError(error,
          stackTrace: stack, context: {'where': '[NotificationService] Failed to get pending notifications'});
      return const [];
    }
  }

  Future<void> cancelNotification(Object id) async {
    await initialize();
    if (!isNative) return;
    try {
      // Convert string ID to numeric ID (same as scheduling)
      await _plugin.cancel(id: _convertToNumericId(id));
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[NotificationService] Failed to cancel notification'});
    }
  }

  Future<void> cancelAllNotifications() async {
    await initialize();
    if (!isNative) return;
    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (error, stack) {
      reportError(error,
          stackTrace: stack, context: {'where': '[NotificationService] Failed to cancel all notifications'});
    }
  }

  /// Schedules many one-time notifications, without asking for permission:
  /// the caller checks it first. A pending notification with the same id is
  /// replaced.
  Future<void> scheduleBatch(List<ScheduledNotification> notifications) async {
    await initialize();
    if (!isNative || notifications.isEmpty) return;
    final mode = await _scheduleMode();
    for (final n in notifications) {
      await _plugin.zonedSchedule(
        id: n.id,
        title: _ensureRtl(n.title),
        body: _ensureRtl(n.body),
        scheduledDate: tz.TZDateTime.from(n.at, tz.local),
        notificationDetails: _details,
        androidScheduleMode: mode,
        payload: jsonEncode(n.extra),
      );
    }
  }

  /// Cancels pending notifications by their numeric ids.
  Future<void> cancelBatch(List<int> ids) async {
    await initialize();
    if (!isNative || ids.isEmpty) return;
    for (final id in ids) {
      await _plugin.cancel(id: id);
    }
  }

  /// The app's notification settings, to turn notifications back on.
  Future<bool> openNotificationSettings() async {
    if (!isNative) return false;
    try {
      await _android?.openAppNotificationSettings();
      return true;
    } catch (error, stack) {
      reportError(error,
          stackTrace: stack, context: {'where': '[NotificationService] Failed to open notification settings'});
      return false;
    }
  }
}

final NotificationService notificationService = NotificationService.instance;
