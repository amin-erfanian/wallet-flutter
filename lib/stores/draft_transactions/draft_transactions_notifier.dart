// Port of stores/draft-transactions (state, getters, actions): the bank SMS
// waiting to be confirmed as transactions.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../index_db/simple_stores.dart';
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../plugins/toast/toast.dart';
import '../../services/sms_reader_service.dart' show smsReaderService;
import '../../utilities/error_reporter.dart';
import '../../utilities/get_formatted_date.dart' show jalaaliDateToComparable;
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import '../../utilities/sms_extracter/sms_extracter.dart';
import '../../utilities/sms_hash.dart';
import '../resource/resource_notifier.dart';

export '../../utilities/rec.dart';

const _sourceSms = 'sms';
const _statusPending = 'pending';
const _smsSyncLookbackMs = 1000 * 60 * 60 * 24 * 7; // 7 days
const _processedSmsRetentionMs = 1000 * 60 * 60 * 24 * 90; // 90 days
const _duplicateTimeToleranceMs = 60000;

class DraftTransactionsState {
  const DraftTransactionsState({this.draftTransactionList = const [], this.isLoading = false});

  final List<Rec> draftTransactionList;
  final bool isLoading;

  DraftTransactionsState copyWith({List<Rec>? draftTransactionList, bool? isLoading}) => DraftTransactionsState(
        draftTransactionList: draftTransactionList ?? this.draftTransactionList,
        isLoading: isLoading ?? this.isLoading,
      );
}

final draftTransactionsProvider =
    NotifierProvider<DraftTransactionsNotifier, DraftTransactionsState>(DraftTransactionsNotifier.new);

Rec? getResourceSnapshot(Rec? resource) {
  if (resource == null) return null;
  return {
    for (final key in ['id', 'name', 'icon', 'color', 'currency', 'type']) key: resource[key],
  };
}

Object? _resourceIdOf(Rec? draft) {
  final id = draft?['resourceId'];
  return jsTruthy(id) ? id : (draft?['resource'] as Map?)?['id'];
}

/// `new Date(createdAt).getTime()`, null for a missing or invalid one.
int? _createdAtOf(Rec? draft) => DateTime.tryParse('${draft?['createdAt'] ?? ''}')?.millisecondsSinceEpoch;

/// getters.js `sortedTransactionList`: newest first, each with its wallet's
/// current look.
final sortedDraftTransactionsProvider = Provider<List<Rec>>((ref) {
  final drafts = ref.watch(draftTransactionsProvider.select((s) => s.draftTransactionList));
  final allResources = ref.watch(resourceProvider.select((s) => s.allResources));

  num toComparable(Rec draft) {
    final date = draft['date'];
    if (jsTruthy(date)) {
      try {
        return jalaaliDateToComparable('$date');
      } catch (error) {
        debugPrint('[DraftTransactions] Failed to parse date: $error');
      }
    }
    return _createdAtOf(draft) ?? 0;
  }

  // A draft stores its wallet as it was when the SMS arrived; show the
  // wallet's current name, icon and color instead (e.g. its bank logo)
  final liveResources = {
    for (final resource in allResources)
      if (!jsTruthy(resource['isDeleted'])) resource['id']: resource,
  };
  return jsSorted(
    [
      for (final draft in drafts)
        if (liveResources[_resourceIdOf(draft)] case final live?)
          {...draft, 'resource': getResourceSnapshot(live)}
        else
          draft,
    ],
    (a, b) {
      final dateComparison = toComparable(b) - toComparable(a);
      if (dateComparison != 0) return dateComparison.sign.toInt();
      return (_createdAtOf(b) ?? 0) - (_createdAtOf(a) ?? 0);
    },
  );
});

bool _isSameDraft(Rec draft, {required String text, required String? phoneNumber, required Object? timestamp}) {
  if (draft['rawText'] != text) return false;
  if (jsTruthy(phoneNumber) && draft['phoneNumber'] != phoneNumber) return false;
  final draftTime = _createdAtOf(draft);
  if (draftTime == null) return false;
  return (draftTime - normalizeTimestamp(timestamp)).abs() < _duplicateTimeToleranceMs;
}

class DraftTransactionsNotifier extends Notifier<DraftTransactionsState> {
  @override
  DraftTransactionsState build() => const DraftTransactionsState();

  void _setDrafts(List<Rec> drafts) => state = state.copyWith(draftTransactionList: drafts);

  void _report(Object error, StackTrace stack, String where) =>
      reportError(error, stackTrace: stack, context: {'where': '[DraftTransactions] $where'});

  int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<void> loadDraftTransactions() async {
    state = state.copyWith(isLoading: true);
    try {
      _setDrafts(await idbGetDraftTransactions());
      await reconcileDraftResources();
    } catch (error, stack) {
      _report(error, stack, 'Failed to load drafts');
      toast.error('دریافت تراکنش‌های پیش‌نویس با خطا مواجه شد.');
    } finally {
      if (ref.mounted) state = state.copyWith(isLoading: false);
    }
  }

  /// [payload]: `{body|text, address|phoneNumber, timestamp, source?}`. The
  /// saved draft, or null when the message makes none.
  Future<Rec?> addDraftTransactionFromSms(
    Rec payload, {
    String? messageHash,
    bool skipProcessedCheck = false,
  }) async {
    final trimmedText = '${payload['body'] ?? payload['text'] ?? ''}'.trim();
    if (trimmedText.isEmpty) return null;

    final timestamp = normalizeTimestamp(jsTruthy(payload['timestamp']) ? payload['timestamp'] : _now);
    final address = jsTruthy(payload['address']) ? payload['address'] : payload['phoneNumber'];
    final phone = normalizePhoneNumber(address);
    final normalizedPhone = phone.isEmpty ? null : phone;

    final isDuplicate = state.draftTransactionList
        .any((draft) => _isSameDraft(draft, text: trimmedText, phoneNumber: normalizedPhone, timestamp: timestamp));
    if (isDuplicate) return null;

    final hash = jsTruthy(messageHash)
        ? messageHash!
        : buildDraftProcessedHash(body: trimmedText, phoneNumber: normalizedPhone);

    if (!skipProcessedCheck && await idbHasProcessedSms(hash)) return null;

    final resource = await matchResourceByPhoneNumber(normalizedPhone, trimmedText);
    // No live wallet reads this sender (e.g. its wallet was deleted), or the
    // SMS is for an account none of its wallets has. Leave the SMS
    // unprocessed so a wallet added later for it isn't blocked by it as a
    // duplicate.
    if (resource == null) return null;
    final resourceSnapshot = getResourceSnapshot(resource)!;

    final metadata =
        extractSmsMetadata(trimmedText, bankKey: resource['bankKey'], cardNumber: resource['cardNumber']);

    final amount = metadata['amount'] as Map?;
    if (amount == null) {
      if (!skipProcessedCheck) await idbMarkSmsProcessed(hash: hash, timestamp: timestamp);
      return null;
    }

    final draftTransaction = <String, dynamic>{
      'id': ObjectId().toHexString(),
      'createdAt': jsIsoString(DateTime.fromMillisecondsSinceEpoch(timestamp)),
      'rawText': trimmedText,
      'phoneNumber': normalizedPhone,
      'source': jsTruthy(payload['source']) ? payload['source'] : _sourceSms,
      'status': _statusPending,
      'type': metadata['type'],
      'date': (metadata['date'] as Map?)?['value'],
      'time': (metadata['time'] as Map?)?['value'],
      'amount': amount['value'],
      'amountCurrency': amount['currency'],
      'amountLabel': amount['normalized'] ?? amount['raw'],
      'metadata': metadata,
      'resource': resourceSnapshot,
      'resourceId': resourceSnapshot['id'],
      'meta': {
        'originalTimestamp': timestamp,
        'sourceAddress': jsTruthy(address) ? address : null,
      },
    };

    try {
      await idbStoreDraftTransaction(draftTransaction);
      _setDrafts([...state.draftTransactionList, draftTransaction]);
      await idbMarkSmsProcessed(hash: hash, timestamp: timestamp);
      return draftTransaction;
    } catch (error, stack) {
      _report(error, stack, 'Failed to store draft transaction');
      toast.error('ذخیره پیش‌نویس تراکنش با خطا مواجه شد.');
      rethrow;
    }
  }

  Future<void> removeDraftTransaction(String? draftId) async {
    if (!jsTruthy(draftId)) return;
    try {
      final draft = state.draftTransactionList.where((d) => d['id'] == draftId).firstOrNull;

      await idbDeleteDraftTransaction(draftId);
      _setDrafts([
        for (final d in state.draftTransactionList)
          if (d['id'] != draftId) d,
      ]);

      if (draft != null) {
        final original = (draft['meta'] as Map?)?['originalTimestamp'];
        await idbMarkSmsProcessed(
          hash: jsTruthy(draft['messageHash'])
              ? '${draft['messageHash']}'
              : buildDraftProcessedHash(
                  body: draft['rawText'] as String?, phoneNumber: draft['phoneNumber'] as String?),
          timestamp: original is num && original != 0 ? original.toInt() : _createdAtOf(draft),
        );
      }
    } catch (error, stack) {
      _report(error, stack, 'Failed to delete draft');
      toast.error('حذف پیش‌نویس تراکنش با خطا مواجه شد.');
      rethrow;
    }
  }

  Future<List<Rec>> _allResources() async {
    if (ref.read(resourceProvider).allResources.isEmpty) {
      await ref.read(resourceProvider.notifier).getAllResources();
    }
    return ref.read(resourceProvider).allResources;
  }

  /// Drafts whose wallet is deleted move to another active wallet reading the
  /// same number. If there's none, they're removed and their SMS unmarked, so
  /// a wallet added later for that number can take the same message.
  Future<void> reconcileDraftResources() async {
    if (state.draftTransactionList.isEmpty) return;
    final liveIds = {
      for (final resource in await _allResources())
        if (!jsTruthy(resource['isDeleted'])) resource['id'],
    };

    final kept = <Rec>[];
    for (final draft in state.draftTransactionList) {
      final resourceId = _resourceIdOf(draft);
      if (jsTruthy(resourceId) && liveIds.contains(resourceId)) {
        kept.add(draft);
        continue;
      }

      try {
        final phoneNumber = draft['phoneNumber'] as String?;
        final rawText = draft['rawText'] as String?;
        final resource = await findResourceByPhoneNumber(phoneNumber, rawText);
        if (resource != null) {
          final relinked = {...draft, 'resource': resource, 'resourceId': resource['id']};
          await idbStoreDraftTransaction(relinked);
          kept.add(relinked);
          continue;
        }

        await idbDeleteDraftTransaction(draft['id'] as String?);
        await idbUnmarkSmsProcessed(buildDraftProcessedHash(body: rawText, phoneNumber: phoneNumber));
      } catch (error, stack) {
        _report(error, stack, 'Failed to reconcile draft resource');
        kept.add(draft);
      }
    }
    _setDrafts(kept);
  }

  Future<void> markDraftAsSubmitted(String? draftId) => removeDraftTransaction(draftId);

  Future<void> clearDraftTransactions() async {
    try {
      await idbClearDraftTransactions();
      _setDrafts([]);
    } catch (error, stack) {
      _report(error, stack, 'Failed to clear drafts');
      toast.error('پاکسازی تراکنش‌های پیش‌نویس با خطا مواجه شد.');
      rethrow;
    }
  }

  Future<Rec?> findResourceByPhoneNumber(String? normalizedPhone, String? text) async =>
      getResourceSnapshot(await matchResourceByPhoneNumber(normalizedPhone, text));

  /// Among the wallets reading this sender, the one the SMS text belongs to:
  /// a wallet whose account number is in the SMS beats one without (see
  /// pickSmsWallet). Without text, the first wallet reading the sender.
  Future<Rec?> matchResourceByPhoneNumber(String? normalizedPhone, String? text) async {
    if (!jsTruthy(normalizedPhone)) return null;
    try {
      final candidates = [
        for (final resource in await _allResources())
          if (jsTruthy(resource['smsReadingEnabled']) &&
              !jsTruthy(resource['isDeleted']) &&
              (resource['smsPhoneNumbers'] as List? ?? const [])
                  .any((phone) => normalizePhoneNumber(phone) == normalizedPhone))
            resource,
      ];
      if (!jsTruthy(text)) return candidates.firstOrNull;
      return pickSmsWallet(text, candidates);
    } catch (error, stack) {
      _report(error, stack, 'Failed to match resource for phone number');
      return null;
    }
  }

  /// The draft keeps a snapshot of the resource taken when the SMS arrived.
  /// That resource may have been deleted since, so re-resolve it against the
  /// live list before submitting; otherwise the balance would be applied to a
  /// hidden (soft-deleted) resource.
  Future<Rec?> resolveDraftResource(Rec? draft) async {
    final resourceId = _resourceIdOf(draft);
    try {
      for (final resource in await _allResources()) {
        if (resource['id'] == resourceId && !jsTruthy(resource['isDeleted'])) return getResourceSnapshot(resource);
      }
    } catch (error, stack) {
      _report(error, stack, 'Failed to resolve draft resource');
    }
    return findResourceByPhoneNumber(draft?['phoneNumber'] as String?, draft?['rawText'] as String?);
  }

  /// Takes the messages the background receiver queued and the inbox's new
  /// ones. Throws [PremiumPurchaseError] (after opening the paywall) for a
  /// user without Plus.
  Future<void> syncMissedSms({bool userInteraction = false}) async {
    if (!await isPremiumUser()) {
      eventBus.publish(AppEvents.premiumPurchase, 'sms-reading');
      throw const PremiumPurchaseError();
    }

    try {
      final latestProcessedTimestamp = await idbGetLatestProcessedTimestamp() ?? 0;

      final since = latestProcessedTimestamp != 0
          ? (latestProcessedTimestamp - _duplicateTimeToleranceMs).clamp(0, latestProcessedTimestamp.abs())
          : _now - _smsSyncLookbackMs;

      final messages = [
        ...await smsReaderService.drainQueuedMessages(),
        ...await smsReaderService.listRecentMessages(since: since),
      ];

      if (messages.isEmpty) {
        await idbPruneProcessedSms(_now - _processedSmsRetentionMs);
        return;
      }

      var addedCount = 0;
      for (final message in messages) {
        final body = '${message['body'] ?? ''}';
        if (body.trim().isEmpty) continue;

        final timestamp = normalizeTimestamp(jsTruthy(message['timestamp']) ? message['timestamp'] : _now);
        final address = jsTruthy(message['normalizedAddress']) ? message['normalizedAddress'] : message['address'];
        final normalizedAddress = normalizePhoneNumber(address);

        final hash = buildDraftProcessedHash(body: body.trim(), phoneNumber: normalizedAddress);
        if (await idbHasProcessedSms(hash)) continue;

        // Check if draft already exists in memory
        final hasDraft = state.draftTransactionList.any((draft) =>
            _isSameDraft(draft, text: body.trim(), phoneNumber: normalizedAddress, timestamp: timestamp));
        if (hasDraft) {
          await idbMarkSmsProcessed(hash: hash, timestamp: timestamp);
          continue;
        }

        try {
          final draft = await addDraftTransactionFromSms(
            {'body': body, 'address': address, 'timestamp': timestamp, 'source': 'sms-sync'},
            messageHash: hash,
            skipProcessedCheck: true,
          );
          if (draft != null) addedCount += 1;
        } catch (error, stack) {
          _report(error, stack, 'Failed to import SMS draft');
        }
      }

      if (addedCount > 0) {
        toast.info('$addedCount پیامک بانکی جدید شناسایی شد.');
      } else if (userInteraction) {
        toast.info('پیامک بانکی جدیدی شناسایی نشد.');
      }

      await idbPruneProcessedSms(_now - _processedSmsRetentionMs);
    } catch (error, stack) {
      _report(error, stack, 'SMS sync failed');
    }
  }
}
