// Port of modules/event-bus/event-bus.js.
// subscribeOn(eventName, callback) -> Subscription with unsubscribe();
// publish(eventName, payload) calls every current subscriber.

import '../../utilities/user_facing_error.dart';

typedef EventCallback = void Function(Object? payload);

class EventSubscription {
  EventSubscription._(this._bus, this.eventName, this.id);
  final EventBus _bus;
  final String eventName;
  final int id;

  void unsubscribe() => _bus._unsubscribe(eventName, id);
}

class EventBus {
  final Map<String, Map<int, EventCallback>> _eventsSubscriberMap = {};
  int _lastId = 0;

  EventSubscription subscribeOn(String eventName, EventCallback callback) {
    final id = ++_lastId;
    _eventsSubscriberMap.putIfAbsent(eventName, () => {})[id] = callback;
    return EventSubscription._(this, eventName, id);
  }

  void publish(String eventName, [Object? payload]) {
    final subscribers = _eventsSubscriberMap[eventName];
    if (subscribers == null) return;
    // Copy so a subscriber may unsubscribe while being called.
    for (final callback in List.of(subscribers.values)) {
      callback(payload);
    }
  }

  void _unsubscribe(String eventName, int id) {
    final subscribers = _eventsSubscriberMap[eventName];
    if (subscribers == null) return;
    subscribers.remove(id);
    if (subscribers.isEmpty) _eventsSubscriberMap.remove(eventName);
  }
}

/// modules/event-bus/index.js: the app-wide singleton.
final EventBus eventBus = EventBus();

/// Event names used across the app.
class AppEvents {
  static const premiumPurchase = 'PREMIUM_PURCHASE';
}

/// What the stores throw after publishing PREMIUM_PURCHASE:
/// `throw { code: 'PREMIUM_PURCHASE', message: 'لطفا اشتراک تهیه فرمایید.' }`.
class PremiumPurchaseError implements Exception, UserFacingError {
  const PremiumPurchaseError([this.message = 'لطفا اشتراک تهیه فرمایید.']);

  final String code = AppEvents.premiumPurchase;
  final String message;

  @override
  String toString() => message;
}
