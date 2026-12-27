// Port of utilities/sms-extracter/native-entry.js. In the Vue app the Android
// SMS receiver ran a JS bundle of the extractor in QuickJS; here it starts
// [smsExtractorMain] in a headless Flutter engine (SmsExtractor.kt), so
// background notifications use exactly the same extractor as the app.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'fallback.dart' show buildEmptyResult;
import 'sms_extracter.dart';

/// Used by SmsExtractor.kt too.
const smsExtractorChannel = 'poolato/sms_extractor';

String extractToJson(String text, String? contextJson) {
  final context =
      contextJson == null || contextJson.isEmpty ? <String, dynamic>{} : jsonDecode(contextJson) as Map<String, dynamic>;
  // Same wallet pick as draft transactions: an SMS for an account no wallet
  // reads gives an empty result, so the receiver neither queues nor notifies
  final wallets = [for (final w in context['wallets'] as List? ?? const []) Map<String, dynamic>.from(w as Map)];
  final wallet = wallets.isNotEmpty ? pickSmsWallet(text, wallets) : context;
  if (wallet == null) return jsonEncode(buildEmptyResult());
  return jsonEncode(extractSmsMetadata(text, bankKey: wallet['bankKey'], cardNumber: wallet['cardNumber']));
}

/// The headless engine's entry point: asks the receiver for its message and
/// answers with the extracted JSON. No plugin or database is available here.
@pragma('vm:entry-point')
Future<void> smsExtractorMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(smsExtractorChannel);
  channel.setMethodCallHandler((call) async {
    if (call.method != 'extract') throw MissingPluginException();
    final args = call.arguments as Map;
    return extractToJson('${args['text'] ?? ''}', args['context'] as String?);
  });
  // the handler is set: messages may come now
  await channel.invokeMethod<void>('ready');
}
