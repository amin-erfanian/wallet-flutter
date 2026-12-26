// Port of stores/notifications/actions.js, Android half: the permission
// prompt, the daily "تراکنش‌های امروزت رو ثبت کردی؟" reminder, notifications
// shown right away (the budget warnings) and cancelling. The web push half
// (updateReminderPreferences / subscribeToWebPush) is the PWA's. Plain
// functions: the Pinia store's state (a log of scheduled notifications) was
// never read.
import '../../plugins/toast/toast.dart';
import '../../services/notification_service.dart';
import '../../utilities/error_reporter.dart';

const String dailyTransactionReminderId = 'daily-transaction-reminder';

class NotificationsStore {
  const NotificationsStore._();

  Future<void> initialize() => notificationService.initialize();

  Future<bool> requestNotificationPermissions() async {
    try {
      // Check if already granted
      if (await notificationService.areNotificationsEnabled()) return true;

      final permissionStatus = await notificationService.getPermissionStatus();

      // If permission was previously denied, we can't show the popup again
      // (window.alert there; a toast here)
      if (permissionStatus == 'denied') {
        toast.info('لطفا از بخش تنظیمات دستگاه خود، اجازه نمایش یادآور را برای برنامه پولاتو فعال کنید.');
        return false;
      }

      // Request permission - this shows the system popup
      return await notificationService.requestPermissions();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[NotificationsStore] Failed to request permissions'});
      return false;
    }
  }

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

  Future<void> scheduleDailyTransactionReminder([int hour = 19, int minute = 0]) async {
    try {
      await notificationService.scheduleRecurringNotification(
        id: dailyTransactionReminderId,
        title: '⏰ تراکنش‌های امروزت رو ثبت کردی؟',
        body: 'با ثبت روزانه تراکنش‌ها، دخل و خرجت رو بهتر مدیریت کن.',
        hour: hour,
        minute: minute,
        extra: const {'type': 'daily-reminder', 'route': '/'},
      );
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[NotificationsStore] Failed to schedule daily reminder'});
    }
  }

  Future<List<PendingNotification>> getPendingNotifications() => notificationService.getPendingNotifications();

  Future<void> cancelNotification(Object id) => notificationService.cancelNotification(id);

  Future<void> cancelAllNotifications() => notificationService.cancelAllNotifications();
}

const NotificationsStore notificationsStore = NotificationsStore._();
