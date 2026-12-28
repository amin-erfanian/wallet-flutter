// Port of utilities/reminder-limit.utilities.js.
import '../constants/reminder.dart';
import '../modules/event_bus/event_bus.dart';
import 'is_premium_user_utilities.dart';

/// Whether one more reminder can be added: without premium, each item (a
/// loan, a check, a note, a contact) has one, and there's one daily one.
/// Otherwise it opens the premium sheet. [count] is the reminders the item
/// has, or the daily ones.
Future<bool> checkReminderLimit(int count) async {
  if (count < FREE_REMINDERS || await isPremiumUser()) return true;
  eventBus.publish(AppEvents.premiumPurchase, 'reminder');
  return false;
}
