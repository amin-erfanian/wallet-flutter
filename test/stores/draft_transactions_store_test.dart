// Phase 13: the native SMS bridge (a mocked plugin), the reader service and
// the draft-transactions store.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/constants/banks.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/index_db/simple_stores.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/plugins/sms_reader.dart';
import 'package:poolato/services/sms_reader_service.dart';
import 'package:poolato/stores/draft_transactions/draft_transactions_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/utilities/is_premium_user_utilities.dart';
import 'package:poolato/utilities/sms_hash.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

final _melli = '${(BANKS.firstWhere((b) => b['key'] == 'melli')['smsSample'] as List).first}'; // حساب:31005

Rec _bank(String id, {String number = '+98700', String account = '', bool reads = true, bool deleted = false}) => {
      'id': id,
      'name': 'bank $id',
      'type': 'bank',
      'icon': 'credit-card',
      'color': 'blue',
      'currency': 'تومان',
      'currentBalance': 0,
      'openingBalance': 0,
      'index': 0,
      'bankKey': 'melli',
      'accountNumber': account,
      'smsReadingEnabled': reads,
      'smsPhoneNumbers': [number],
      'isDeleted': deleted,
      'lastModified': 1,
    };

class _Native {
  final calls = <String>[];
  Map<Object?, Object?>? tracked;
  bool granted = true;
  List<Map<String, Object?>> queued = [];
  List<Map<String, Object?>> inbox = [];

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    final state = granted ? 'granted' : 'prompt';
    switch (call.method) {
      case 'checkPermissions' || 'requestPermissions':
        return {'read': state, 'receive': state};
      case 'updateTrackedNumbers':
        tracked = call.arguments as Map<Object?, Object?>;
        return {'count': 1};
      case 'drainQueuedSms':
        final messages = queued;
        queued = [];
        return {'messages': messages};
      case 'listRecentMessages':
        return {'messages': inbox};
      default:
        return <String, Object?>{};
    }
  }
}

void main() {
  late _Native native;

  Future<ProviderContainer> boot(WidgetTester tester, List<Rec> resources) async {
    native = _Native();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SmsReader.channel, native.handle);
    smsReaderService.isNative = true;
    premiumUserForTesting = true;
    addTearDown(() {
      smsReaderService.isNative = false;
      premiumUserForTesting = null;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SmsReader.channel, null);
    });
    SharedPreferences.setMockInitialValues({});
    LocalStorage.resetForTesting();
    await LocalStorage.init();
    setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    ResourceNotifier.onResourcesChanged = smsReaderService.updateTrackedNumbersFromResources;
    ResourceNotifier.onWalletDeleted =
        () => container.read(draftTransactionsProvider.notifier).reconcileDraftResources();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const ToastificationWrapper(child: MaterialApp(home: Scaffold())),
    ));
    await tester.runAsync(() async {
      await dbPromise.putRecords('resources', resources);
      await container.read(resourceProvider.notifier).getAllResources();
    });
    return container;
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 600));
    toastification.dismissAll();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.runAsync(smsReaderService.dispose);
  }

  test('numbers, timestamps and hashes are normalized like the Vue app', () {
    expect(normalizePhoneNumber(' 0098 700-1 '), '+987001');
    expect(normalizePhoneNumber('b.melli '), 'B.MELLI');
    expect(normalizePhoneNumber(null), '');
    expect(normalizeTimestamp(1700000000), 1700000000000);
    expect(normalizeTimestamp(1700000000123), 1700000000123);
    // crypto-js SHA256('+98700::سلام::')
    expect(buildDraftProcessedHash(body: ' سلام ', phoneNumber: '+98700'),
        createSmsHash(body: 'سلام', phoneNumber: '+98700'));
  });

  testWidgets('the wallets reading SMS are given to the native reader', (tester) async {
    await boot(tester, [
      _bank('a', number: '0098700', account: '123'),
      _bank('b', number: '+98700'),
      _bank('off', number: '+1', reads: false),
      _bank('gone', number: '+2', deleted: true),
    ]);
    expect(native.tracked!['phoneNumbers'], ['+98700']);
    final context = (native.tracked!['walletContexts'] as Map)['+98700'] as Map;
    expect(context['bankKey'], 'melli');
    expect([for (final w in context['wallets'] as List) (w as Map)['accountNumber']], ['123', null]);
    expect(native.calls, contains('startListening'));
    await end(tester);
  });

  testWidgets('without the permission nothing listens', (tester) async {
    await boot(tester, []);
    native.granted = false;
    await tester.runAsync(() => smsReaderService.updateTrackedNumbersFromResources([_bank('a')]));
    expect(native.calls, contains('requestPermissions'));
    expect(native.calls, isNot(contains('startListening')));
    await end(tester);
  });

  testWidgets('a native message from a known number is published, others not', (tester) async {
    await boot(tester, [_bank('a')]);
    final got = <Object?>[];
    final subscription = eventBus.subscribeOn(knownSmsReceivedEvent, got.add);
    addTearDown(subscription.unsubscribe);
    await tester.runAsync(() => smsReaderService.init(autoRequest: false));
    Future<void> send(String address) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SmsReader.channel.name,
          const StandardMethodCodec()
              .encodeMethodCall(MethodCall('smsReceived', {'address': address, 'body': 'x', 'timestamp': 5})),
          (_) {},
        );
    await send('+98700');
    await send('+98701');
    expect(got, [
      {'address': '+98700', 'body': 'x', 'timestamp': 5},
    ]);
    await end(tester);
  });

  testWidgets('a message makes one draft, once, for the wallet with its account', (tester) async {
    final container = await boot(tester, [
      _bank('other', account: '0109991234'),
      _bank('mine', account: '0101231005'),
    ]);
    final store = container.read(draftTransactionsProvider.notifier);
    List<Rec> list() => container.read(sortedDraftTransactionsProvider);
    final message = {'address': '+98700', 'body': _melli, 'timestamp': 1790000000000};

    await tester.runAsync(() async {
      final draft = await store.addDraftTransactionFromSms(message);
      expect(draft!['amount'], 11475346);
      expect(draft['amountCurrency'], 'ریال');
      expect(draft['type'], 'expense');
      expect(draft['resourceId'], 'mine');
      // the same draft, then the same message long after
      expect(await store.addDraftTransactionFromSms(message), isNull);
      expect(await store.addDraftTransactionFromSms({...message, 'timestamp': 1795000000000}), isNull);
      // a sender no wallet reads, an SMS without an amount
      expect(await store.addDraftTransactionFromSms({...message, 'address': '+1'}), isNull);
      expect(await store.addDraftTransactionFromSms({...message, 'body': 'بانک ملی ایران\nرمز پویا: 123456'}), isNull);
    });
    expect(list(), hasLength(1));

    // it survives a restart, metadata included
    await tester.runAsync(store.loadDraftTransactions);
    expect(list().single['metadata']['account'], '31005');

    // deleting it doesn't let the message come back
    await tester.runAsync(() async {
      await store.removeDraftTransaction(list().single['id'] as String);
      expect(await store.addDraftTransactionFromSms(message), isNull);
    });
    expect(list(), isEmpty);
    await end(tester);
  });

  testWidgets('a deleted wallet gives its drafts to another one, or they go and may return', (tester) async {
    final container = await boot(tester, [_bank('a'), _bank('b')]);
    final store = container.read(draftTransactionsProvider.notifier);
    final resources = container.read(resourceProvider.notifier);
    List<Rec> list() => container.read(draftTransactionsProvider).draftTransactionList;
    final message = {'address': '+98700', 'body': _melli, 'timestamp': 1790000000000};
    await tester.runAsync(() async {
      await store.addDraftTransactionFromSms(message);
      expect(list().single['resourceId'], 'a');
      await resources.deleteResource(_bank('a'));
      expect(list().single['resourceId'], 'b');
      await resources.deleteResource(_bank('b'));
      expect(list(), isEmpty);
      expect(await idbGetDraftTransactions(), isEmpty);
      // a wallet added later for the number can take the message
      await dbPromise.putRecord('resources', _bank('c'));
      await resources.getAllResources();
      expect((await store.addDraftTransactionFromSms(message))!['resourceId'], 'c');
    });
    await end(tester);
  });

  testWidgets('sync takes the queued and the inbox messages once; Plus only', (tester) async {
    final container = await boot(tester, [_bank('a')]);
    final store = container.read(draftTransactionsProvider.notifier);
    final now = DateTime.now().millisecondsSinceEpoch;
    Map<String, Object?> sms(String body) =>
        {'address': '+98700', 'normalizedAddress': '+98700', 'body': body, 'timestamp': now};
    final second = _melli.replaceFirst('11,475,346', '2,000,000');
    await tester.runAsync(() async {
      native.queued = [sms(_melli)];
      native.inbox = [sms(_melli), sms(second), sms(' ')];
      await store.syncMissedSms();
      expect(container.read(draftTransactionsProvider).draftTransactionList, hasLength(2));
      await store.syncMissedSms(userInteraction: true);
      expect(container.read(draftTransactionsProvider).draftTransactionList, hasLength(2));

      premiumUserForTesting = false;
      final asked = <Object?>[];
      final subscription = eventBus.subscribeOn(AppEvents.premiumPurchase, asked.add);
      await expectLater(store.syncMissedSms(), throwsA(isA<PremiumPurchaseError>()));
      subscription.unsubscribe();
      expect(asked, ['sms-reading']);
    });
    await end(tester);
  });
}
