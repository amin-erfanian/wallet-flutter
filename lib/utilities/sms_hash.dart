// Port of utilities/sms-hash.js.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'js_values.dart';

export '../services/sms_reader_service.dart' show normalizePhoneNumber;

String createSmsHash({String body = '', String phoneNumber = '', Object? timestamp = ''}) {
  final normalizedTimestamp = jsTruthy(timestamp) ? '$timestamp' : '';
  return sha256.convert(utf8.encode('${phoneNumber.trim()}::${body.trim()}::$normalizedTimestamp')).toString();
}

int normalizeTimestamp(Object? timestamp) {
  final parsedTimestamp = jsNumber(timestamp);
  if (!parsedTimestamp.isFinite) return DateTime.now().millisecondsSinceEpoch;
  return (parsedTimestamp > 0 && parsedTimestamp < 1000000000000 ? parsedTimestamp * 1000 : parsedTimestamp).toInt();
}

/// The same for every copy of a message: its time isn't part of it.
String buildDraftProcessedHash({String? body, String? phoneNumber}) =>
    createSmsHash(body: body ?? '', phoneNumber: phoneNumber ?? '');
