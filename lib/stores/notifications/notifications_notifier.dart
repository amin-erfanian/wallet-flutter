// Port of stores/notifications/actions.js, Android half: notifications shown
// right away (the budget warnings) and cancelling. The daily "record today's
// transactions" reminder and the permission prompt are the reminder store's
// since 2026-12-27; the web push half is the PWA's. Plain functions: the
// Pinia store's state (a log of scheduled notifications) was never read.
import '../../services/notification_service.dart';
import '../../utilities/error_reporter.dart';

class NotificationsStore {
  const NotificationsStore._();

  Future<void> initialize() => notificationService.initialize();

  Future<void> showNotification({required String title, required String body, Map<String, dynamic> extra = const {}}) async {
    try {
      await notificationService.showNotification(title: title, body: body, extra: extra);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[NotificationsStore] Failed to show notification'});
      rethrow;
    }
  }

  Future<void> createNotification({required String title, required String body}) =>
      showNotification(title: title, body: body);

  Future<List<PendingNotification>> getPendingNotifications() => notificationService.getPendingNotifications();

  Future<void> cancelNotification(Object id) => notificationService.cancelNotification(id);

  Future<void> cancelAllNotifications() => notificationService.cancelAllNotifications();
}

const NotificationsStore notificationsStore = NotificationsStore._();
