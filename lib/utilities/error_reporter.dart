// Port of utilities/error-reporter.js: silent client error reports to /client-errors,
// queued in local storage ('pending-client-errors', max 20), deduped per minute,
// max 50 reports per session. Never throws.
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../config/app_info.dart';
import '../libs/http.dart';
import '../modules/storage_manager/local_storage.dart';

const _endpoint = '/client-errors';
const _queueKey = 'pending-client-errors';
const _maxQueueSize = 20;
const _maxReportsPerSession = 50;
const _dedupeWindow = Duration(seconds: 60);

/// Every report about a transaction changing a wallet balance carries this flag.
const txBalanceFlag = 'tx-balance';

final Map<String, DateTime> _recentFingerprints = {};
int _sentThisSession = 0;
bool _isFlushing = false;
final Expando<bool> _reported = Expando('error-reported');

/// Current route, set by the router (JS used window.location.hash).
String currentRouteForReports = '';

List<dynamic> _readQueue() {
  try {
    final raw = localStorage.getItem(_queueKey);
    return raw == null ? [] : (jsonDecode(raw) as List);
  } catch (_) {
    return [];
  }
}

void _writeQueue(List<dynamic> queue) {
  try {
    final start = queue.length > _maxQueueSize ? queue.length - _maxQueueSize : 0;
    localStorage.setItem(_queueKey, jsonEncode(queue.sublist(start)));
  } catch (_) {}
}

String _fingerprint(String name, String message, String? stack, Map<String, dynamic>? context) {
  final firstFrame = (stack ?? '').split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  final tag = context?['flag'] != null
      ? '[${context!['flag']}:${context['action'] ?? ''}:${context['stage'] ?? ''}] '
      : '';
  final fp = '$tag$name: $message | ${firstFrame.trim()}';
  return fp.length > 300 ? fp.substring(0, 300) : fp;
}

Future<void> flushErrorReports() async {
  if (_isFlushing) return;
  final queue = _readQueue();
  if (queue.isEmpty) return;
  _isFlushing = true;
  try {
    await httpService.post(_endpoint, queue, showErrorNotification: false);
    _writeQueue(_readQueue().sublist(queue.length.clamp(0, _readQueue().length)));
  } catch (_) {
    // keep the queue for the next attempt
  } finally {
    _isFlushing = false;
  }
}

void reportError(Object? error, {StackTrace? stackTrace, String source = 'manual', Map<String, dynamic>? context, bool force = false}) {
  try {
    if (_sentThisSession >= _maxReportsPerSession) return;
    if (error is Object && !force && (_reported[error] ?? false)) return;

    final name = error == null ? 'null' : error.runtimeType.toString();
    final message = error?.toString() ?? 'Unknown error';
    final stack = stackTrace?.toString();
    final fingerprint = _fingerprint(name, message, stack, context);

    final lastSeen = _recentFingerprints[fingerprint];
    if (lastSeen != null && DateTime.now().difference(lastSeen) < _dedupeWindow) return;
    _recentFingerprints[fingerprint] = DateTime.now();

    final report = {
      'name': name,
      'message': message,
      'stack': stack,
      'fingerprint': fingerprint,
      'source': source,
      'appVersion': appVersion,
      'platform': 'android',
      'userAgent': 'flutter',
      'route': currentRouteForReports,
      'context': context,
      'occurredAt': DateTime.now().toUtc().toIso8601String(),
    };

    _sentThisSession += 1;
    _writeQueue([..._readQueue(), report]);
    flushErrorReports();
  } catch (e) {
    debugPrint('reportError failed: $e');
  }
}

/// Failures in the flow that applies a transaction to a wallet balance.
void reportBalanceError(Object? error, {required String action, required String stage, StackTrace? stackTrace, Map<String, dynamic> details = const {}}) {
  reportError(error, stackTrace: stackTrace, context: {
    'flag': txBalanceFlag,
    'action': action,
    'stage': (error is BalanceStageError ? error.balanceStage : null) ?? stage,
    ...details,
  });
  if (error is Object) _reported[error] = true;
}

/// Labels an error with the balance step that threw it.
class BalanceStageError implements Exception {
  BalanceStageError(this.inner, this.balanceStage);
  final Object inner;
  final String balanceStage;
  @override
  String toString() => inner.toString();
}

Future<T> withBalanceStage<T>(String stage, Future<T> Function() fn) async {
  try {
    return await fn();
  } on BalanceStageError {
    rethrow;
  } catch (e) {
    throw BalanceStageError(e, stage);
  }
}
