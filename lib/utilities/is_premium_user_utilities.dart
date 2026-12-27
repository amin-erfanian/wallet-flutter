// Port of utilities/is-premium-user.utilities.js.
// The premium token is an RS256 JWT (sub 'premium', aud 'premium-access') whose
// `uid` must match the auth token's `_id`. Verified with the same public key.
import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:flutter/foundation.dart';

import '../modules/storage_manager/local_storage.dart';

const _publicKey = '''-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAtYDK42LmRzdAUzODwjczJOseZxiH1vDRoVKLLSOqx6Nake4Myj/JL4kQWmKyrgvlH8QWbk7ifKw895QPyj3VGDrmfWPSX0V0zpyKgiP/v13hL99U/ZddITYLCVuPTJA0Pa8J8vmcEscfFLuB51NZud6VWMGFUQVLof6iuWy4aPxw9voChCVpc8yieo4Sogw3AUuiNVQbd2SQP5b90GlJOyo4l5HfNu1RKLxyVeqklk5Vf3DeUnx7Dhl9LB9OrmtBMj1MwVGi+1AWxc70y37pBGpZvcPNruORclqL9cfdNGkGJ4cSHz/kyygY4oHenG8BIU6jQ20JrtMcr02/O3iE8QIDAQAB
-----END PUBLIC KEY-----''';

Map<String, dynamic>? _payload(String jwt) {
  try {
    final part = jwt.split('.')[1];
    return jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(part)))) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// Async like the JS version (callers already await it).
Future<bool> isPremiumUser() async => isPremiumUserSync();

/// A Plus user in tests (a real token can't be signed there). Debug builds only.
@visibleForTesting
bool? premiumUserForTesting;

bool isPremiumUserSync() {
  if (kDebugMode && premiumUserForTesting != null) return premiumUserForTesting!;
  final premiumToken = localStorage.getItem('premium-token');
  if (!LocalStorage.isValidToken(premiumToken)) return false;
  final token = localStorage.getItem('token');
  if (!LocalStorage.isValidToken(token)) return false;
  final authPayload = _payload(token!);

  try {
    final jwt = JWT.verify(
      premiumToken!,
      RSAPublicKey(_publicKey),
      subject: 'premium',
      audience: Audience.one('premium-access'),
    );
    final premiumPayload = jwt.payload as Map<String, dynamic>;
    if (authPayload?['_id'] != premiumPayload['uid']) throw Exception('INVALID_TOKEN');
    return true;
  } catch (e) {
    debugPrint('Premium validation failed: $e');
    return false;
  }
}

const _secondsPerDay = 24 * 60 * 60;

int getPremiumRemainingDays() {
  final premiumToken = localStorage.getItem('premium-token');
  if (!LocalStorage.isValidToken(premiumToken)) return 0;
  final exp = _payload(premiumToken!)?['exp'];
  if (exp is! num) return 0;
  final remaining = exp.toInt() - DateTime.now().millisecondsSinceEpoch ~/ 1000;
  if (remaining <= 0) return 0;
  return remaining ~/ _secondsPerDay;
}
