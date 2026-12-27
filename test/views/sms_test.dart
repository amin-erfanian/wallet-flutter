// Phase 13 in the real app: the messages list, their settings page, the
// conversations and info sheets and the dashboard widget open without a layout
// or lifecycle error on a usual and on a small phone, and their flows work.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/shared/sms_conversations_bottom_sheet_component.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/plugins/sms_reader.dart';
import 'package:poolato/services/sms_reader_service.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/draft_transactions/draft_transactions_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:poolato/utilities/is_premium_user_utilities.dart';
import 'package:poolato/views/add_resource/add_bank_resource.dart';
import 'package:toastification/toastification.dart';

import '../support/app_harness.dart';

const _long = 'کیف پولی با یک نام خیلی خیلی طولانی که در یک خط جا نمی‌شود و باید کوتاه شود';

Rec _draft(String id, {num? amount = 11475340, String? type = 'expense', String wallet = 'bank1', String? date}) => {
      'id': id,
      'createdAt': '2026-10-22T08:00:00.000Z',
      'rawText': 'sms $id',
      'phoneNumber': '+98700',
      'source': 'sms',
      'status': 'pending',
      'type': type,
      'date': date ?? daysFromNow(-1),
      'time': '08:34',
      'amount': amount,
      'amountCurrency': 'ریال',
      'metadata': {
        'amount': {'value': amount, 'currency': 'ریال', 'polarity': null},
      },
      'resource': {'id': wallet, 'name': 'old', 'icon': 'credit-card', 'color': 'blue', 'currency': 'تومان'},
      'resourceId': wallet,
    };

Future<ProviderContainer> _boot(WidgetTester tester, Size size, {bool premium = true, int drafts = 4}) async {
  premiumUserForTesting = premium;
  final container = await bootApp(tester, size);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SmsReader.channel, (call) async {
    return switch (call.method) {
      'listConversations' => {
          'conversations': [
            for (final (i, number) in ['+98700', '+98701', 'MELLI'].indexed)
              {
                'address': number,
                'normalizedAddress': number,
                'displayAddress': number,
                'lastMessage': i == 1 ? 'متن پیامک بانکی خیلی طولانی ' * 12 : 'متن',
                'timestamp': 1790000000000,
              },
          ],
        },
      'checkPermissions' || 'requestPermissions' => {'read': 'granted', 'receive': 'granted'},
      _ => <String, Object?>{},
    };
  });
  // the hooks app.dart sets on Android
  smsReaderService.isNative = true;
  BankSmsHooks.ensurePermissions = smsReaderService.ensurePermissions;
  BankSmsHooks.normalizePhoneNumber = normalizePhoneNumber;
  BankSmsHooks.pickConversation = showSmsConversations;
  addTearDown(() {
    premiumUserForTesting = null;
    smsReaderService.isNative = false;
    BankSmsHooks.ensurePermissions = null;
    BankSmsHooks.normalizePhoneNumber = null;
    BankSmsHooks.pickConversation = null;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SmsReader.channel, null);
  });
  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', [
      for (final (i, (name, numbers, reads)) in [
        (_long, ['+98700', '+987001234567890'], true),
        ('بانک دوم', <String>[], true),
        ('بانک سوم', <String>[], false),
      ].indexed)
        {
          'id': 'bank${i + 1}',
          'name': name,
          'type': 'bank',
          'icon': 'credit-card',
          'color': 'blue',
          'currency': 'تومان',
          'currentBalance': 1000,
          'openingBalance': 1000,
          'index': 5 + i,
          'smsReadingEnabled': reads,
          'smsPhoneNumbers': numbers,
          'lastModified': 1,
        },
    ]);
    await dbPromise.putRecords('draft-transactions', [
      for (final draft in [
        _draft('d1', date: daysFromNow(0)),
        _draft('d2', type: 'income', amount: 1234567890123450),
        _draft('d3', type: null, date: daysFromNow(-3)),
        _draft('d4', date: daysFromNow(-9)),
      ].take(drafts))
        draft,
    ]);
    await container.read(resourceProvider.notifier).getResourceList();
    await container.read(draftTransactionsProvider.notifier).loadDraftTransactions();
  });
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return container;
}

Future<void> _go(WidgetTester tester, String path) async {
  await tester.runAsync(() async {
    routerOf(tester).go(path);
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: path);
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 600));
  toastification.dismissAll();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [('usual', usualPhone), ('small', smallPhone)]) {
    testWidgets('the pages, sheets and widget of phase 13 open ($name phone)', (tester) async {
      final container = await _boot(tester, size);
      await _go(tester, '/');
      // the three newest, in order
      final widgetCard = byKey('dashboard-widget-tx-messages');
      expect(widgetCard, findsOneWidget);
      expect(find.text('4 پیامک جدید'), findsOneWidget);
      expect(byKey('dashboard-draft-d3'), findsOneWidget);
      expect(byKey('dashboard-draft-d4'), findsNothing);
      await scrollThrough(tester);
      expect(tester.takeException(), isNull);

      await _go(tester, '/tx-messages-list');
      expect(byKey('draft-d4'), findsOneWidget);
      // rial SMS, toman wallet; its wallet's present name
      expect(find.descendant(of: byKey('draft-d1'), matching: find.text('1,147,534')), findsOneWidget);
      expect(find.descendant(of: byKey('draft-d1'), matching: find.text(_long)), findsOneWidget);
      await tapOn(tester, byKey('messages-info'));
      expect(byKey('messages-info-support'), findsOneWidget);
      await tapOn(tester, byKey('messages-info-close'));
      expect(tester.takeException(), isNull);

      await _go(tester, '/tx-messages');
      expect(find.text('خواندن پیامک فعال نشده'), findsOneWidget);
      expect(find.text('سرشماره بانکی اضافه نشده'), findsOneWidget);
      expect(find.text('+987001234567890'), findsOneWidget);
      await scrollThrough(tester);
      // a wallet opens its form, whose SMS section picks a sender
      await tapOn(tester, byKey('messages-wallet-bank2'));
      expect(find.byType(AddBankResource), findsOneWidget);
      expect(tester.takeException(), isNull);
      await scrollThrough(tester, sheet: true);
      final context = tester.element(find.byType(AddBankResource));
      Rec? picked;
      BankSmsHooks.pickConversation!(context, ['+98700']).then((value) => picked = value).ignore();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // already chosen: can't be picked again
      await tapOn(tester, byKey('sms-conversation-+98700'));
      expect(picked, isNull);
      await tapOn(tester, byKey('sms-conversation-+98701'));
      expect(picked!['normalizedAddress'], '+98701');
      Navigator.of(tester.element(find.byType(AddBankResource))).pop();
      await tester.pumpAndSettle();
      await endApp(tester, container);
    });
  }

  testWidgets('a draft becomes a transaction, another is deleted', (tester) async {
    final container = await _boot(tester, usualPhone);
    await _go(tester, '/tx-messages-list');
    List<Object?> ids() => [for (final d in container.read(sortedDraftTransactionsProvider)) d['id']];

    await tester.runAsync(() async {
      await tester.tap(byKey('draft-delete-d2'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(ids(), ['d1', 'd3', 'd4']);

    // the default category an expense starts with
    final category = container.read(categoryProvider).categories.firstWhere((c) => c['type'] == 'expense');
    container.read(userProvider.notifier).patch({'expense': category['id']});
    final before = container.read(transactionProvider).transactionList.length;
    await tester.runAsync(() async {
      await tester.tap(byKey('draft-d1'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('1,147,534'), findsWidgets);
    await saveWith(tester, byKey('add-transaction-submit'));
    await _drainToasts(tester);
    expect(container.read(transactionProvider).transactionList.length, before + 1);
    final saved = container.read(transactionProvider).transactionList.firstWhere((t) => t['amount'] == 1147534);
    expect((saved['resource'] as Map)['id'], 'bank1');
    expect(ids(), ['d3', 'd4']);
    await endApp(tester, container);
  });

  testWidgets('no messages, and no Plus', (tester) async {
    final container = await _boot(tester, smallPhone, drafts: 0);
    await _go(tester, '/tx-messages-list');
    expect(find.text('هیچ پیامک بانکی تازه‌ای ندارید.'), findsOneWidget);
    await _go(tester, '/');
    expect(find.text('هیچ پیامک بانکی جدیدی برای شما شناسایی نشده است!'), findsOneWidget);
    premiumUserForTesting = false;
    await _go(tester, '/tx-messages-list');
    await tapOn(tester, byKey('drafts-renew-premium'));
    expect(tester.takeException(), isNull);
    await endApp(tester, container);
  });
}
