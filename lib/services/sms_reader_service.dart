// Port of services/sms-reader.service.js.
// listRecentMessages' fallback for old APKs without the native method
// (listRecentMessagesFromConversations) isn't needed: the plugin ships with
// the app.
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../modules/event_bus/event_bus.dart';
import '../plugins/sms_reader.dart';
import '../utilities/error_reporter.dart';
import '../utilities/js_values.dart';
import '../utilities/rec.dart';

/// SMS_READER_EVENTS.KNOWN_SMS_RECEIVED: `{address, body, timestamp}`.
const knownSmsReceivedEvent = 'sms-reader:known-sms-received';

class SmsReaderService {
  /// Capacitor.isNativePlatform().
  bool isNative = !kIsWeb && Platform.isAndroid;

  bool _hasListener = false;
  bool _isListening = false;
  Set<String> _trackedNumbers = {};

  SmsReader get _plugin => SmsReader.instance;

  String normalizePhoneNumber(Object? value) {
    if (!jsTruthy(value)) return '';
    final trimmed = '$value'.trim();
    final digits = trimmed.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('00')) return '+${digits.substring(2)}';
    if (digits.isNotEmpty) return digits;
    return trimmed.toUpperCase();
  }

  Future<void> init({bool autoRequest = true}) async {
    if (!isNative) return;
    if (!_hasListener) {
      _hasListener = true;
      _plugin.addSmsReceivedListener((payload) {
        final normalized = normalizePhoneNumber(
            jsTruthy(payload['normalizedAddress']) ? payload['normalizedAddress'] : payload['address']);
        if (!_trackedNumbers.contains(normalized)) return;
        eventBus.publish(knownSmsReceivedEvent, {
          'address': normalized.isNotEmpty ? normalized : payload['address'],
          'body': payload['body'] ?? '',
          'timestamp':
              jsTruthy(payload['timestamp']) ? payload['timestamp'] : DateTime.now().millisecondsSinceEpoch,
        });
      });
    }
    await startListening(autoRequest);
  }

  Future<Rec> checkPermissions() async {
    if (!isNative) return {'read': 'granted', 'receive': 'granted'};
    try {
      return await _plugin.checkPermissions();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SmsReader] Failed to check permissions'});
      return {'read': 'denied', 'receive': 'denied'};
    }
  }

  Future<Rec> requestPermissions() async {
    if (!isNative) return {'read': 'granted', 'receive': 'granted'};
    try {
      return await _plugin.requestPermissions();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SmsReader] Failed to request permissions'});
      return {'read': 'denied', 'receive': 'denied'};
    }
  }

  Future<bool> ensurePermissions([bool autoRequest = true]) async {
    bool isGranted(Rec status) => status['read'] == 'granted' && status['receive'] == 'granted';
    if (isGranted(await checkPermissions())) return true;
    return autoRequest && isGranted(await requestPermissions());
  }

  Future<List<Rec>> listConversations([int limit = 50]) async {
    if (!isNative) return [];
    return _plugin.listConversations(limit: limit);
  }

  Future<List<Rec>> listRecentMessages({int? since, int? limit}) async {
    if (!isNative) return [];
    try {
      return await _plugin.listRecentMessages(since: since, limit: limit);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SmsReader] Failed to list recent messages'});
      return [];
    }
  }

  Future<List<Rec>> drainQueuedMessages() async {
    if (!isNative) return [];
    try {
      return await _plugin.drainQueuedSms();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SmsReader] Failed to drain queued sms'});
      return [];
    }
  }

  Future<void> updateTrackedNumbersFromResources([List<Rec> resources = const []]) async {
    if (!isNative) return;
    final next = <String>{};
    // Wallet info the native receiver passes to the sms extractor, so its
    // notification uses the same bank detection and wallet pick (by account
    // number) as draft transactions.
    final walletContexts = <String, dynamic>{};
    for (final resource in resources) {
      final numbers = resource['smsPhoneNumbers'];
      if (!jsTruthy(resource['smsReadingEnabled']) || jsTruthy(resource['isDeleted'])) continue;
      if (numbers is! List) continue;
      for (final number in numbers) {
        final normalized = normalizePhoneNumber(number);
        if (normalized.isEmpty) continue;
        next.add(normalized);
        Object? orNull(Object? value) => jsTruthy(value) ? '$value' : null;
        final wallet = {
          'bankKey': orNull(resource['bankKey']),
          'cardNumber': orNull(resource['cardNumber']),
          'accountNumber': orNull(resource['accountNumber']),
        };
        final context = walletContexts.putIfAbsent(normalized, () => {...wallet, 'wallets': <Object?>[]}) as Map;
        (context['wallets'] as List).add(wallet);
      }
    }

    _trackedNumbers = next;
    try {
      await _plugin.updateTrackedNumbers(phoneNumbers: next.toList(), walletContexts: walletContexts);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SmsReader] Failed to update tracked numbers'});
    }

    if (_trackedNumbers.isNotEmpty) {
      await startListening();
    } else {
      await stopListening();
    }
  }

  Future<bool> startListening([bool autoRequest = true]) async {
    if (!isNative || _isListening) return _isListening;
    if (!await ensurePermissions(autoRequest)) return false;
    try {
      await _plugin.startListening();
      _isListening = true;
      return true;
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SmsReader] Failed to start listening'});
      return false;
    }
  }

  Future<void> stopListening() async {
    if (!isNative || !_isListening) return;
    try {
      await _plugin.stopListening();
      _isListening = false;
    } catch (error) {
      debugPrint('[SmsReader] Failed to stop listening: $error');
    }
  }

  Future<void> dispose() async {
    if (_hasListener) {
      _plugin.removeSmsReceivedListener();
      _hasListener = false;
    }
    await stopListening();
  }
}

final SmsReaderService smsReaderService = SmsReaderService();

String normalizePhoneNumber(Object? value) => smsReaderService.normalizePhoneNumber(value);
