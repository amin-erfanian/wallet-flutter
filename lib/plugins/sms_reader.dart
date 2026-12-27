// Port of plugins/sms-reader.js: the native SMS plugin (SmsReaderPlugin.kt),
// with the methods and the payloads of the Capacitor plugin.
import 'package:flutter/services.dart';

import '../utilities/rec.dart';

class SmsReader {
  SmsReader._();
  static final SmsReader instance = SmsReader._();

  static const channel = MethodChannel('poolato/sms_reader');

  void Function(Rec payload)? _onSmsReceived;

  /// addListener('smsReceived', …): one listener, like the service needs.
  void addSmsReceivedListener(void Function(Rec payload) listener) {
    _onSmsReceived = listener;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'smsReceived') {
        _onSmsReceived?.call(Map<String, dynamic>.from(call.arguments as Map? ?? const {}));
      }
    });
  }

  void removeSmsReceivedListener() {
    _onSmsReceived = null;
    channel.setMethodCallHandler(null);
  }

  Future<Rec> _invoke(String method, [Map<String, Object?>? arguments]) async =>
      Map<String, dynamic>.from(await channel.invokeMethod<Map<Object?, Object?>>(method, arguments) ?? const {});

  List<Rec> _records(Object? list) =>
      [for (final item in list as List? ?? const []) Map<String, dynamic>.from(item as Map)];

  /// `{read, receive}`: 'granted' | 'denied' | 'prompt' | 'prompt-with-rationale'.
  Future<Rec> checkPermissions() => _invoke('checkPermissions');
  Future<Rec> requestPermissions() => _invoke('requestPermissions');

  Future<List<Rec>> listConversations({int limit = 50}) async =>
      _records((await _invoke('listConversations', {'limit': limit}))['conversations']);

  Future<List<Rec>> listRecentMessages({int? since, int? limit}) async => _records(
      (await _invoke('listRecentMessages', {'since': ?since, 'limit': ?limit}))['messages']);

  Future<List<Rec>> drainQueuedSms() async => _records((await _invoke('drainQueuedSms'))['messages']);

  Future<void> updateTrackedNumbers({required List<String> phoneNumbers, required Rec walletContexts}) =>
      _invoke('updateTrackedNumbers', {
        'phoneNumbers': phoneNumbers,
        'walletContexts': walletContexts,
      });

  Future<void> startListening() => _invoke('startListening');
  Future<void> stopListening() => _invoke('stopListening');
}
