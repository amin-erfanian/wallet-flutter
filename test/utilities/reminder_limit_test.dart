import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/utilities/is_premium_user_utilities.dart';
import 'package:poolato/utilities/reminder_limit_utilities.dart';

void main() {
  late List<Object?> opened;
  late EventSubscription subscription;
  setUp(() {
    opened = [];
    subscription = eventBus.subscribeOn(AppEvents.premiumPurchase, opened.add);
  });
  tearDown(() {
    subscription.unsubscribe();
    premiumUserForTesting = null;
  });

  test('free users have one, the second opens the premium sheet', () async {
    premiumUserForTesting = false;
    expect(await checkReminderLimit(0), isTrue);
    expect(opened, isEmpty);
    expect(await checkReminderLimit(1), isFalse);
    expect(opened, ['reminder']);
  });

  test('premium users have only the app limit', () async {
    premiumUserForTesting = true;
    expect(await checkReminderLimit(4), isTrue);
    expect(opened, isEmpty);
  });
}
