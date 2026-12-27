// Port of src/test/bank-sms-handlers.test.js and extract-sms-metadata.test.js.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/constants/banks.dart';
import 'package:poolato/utilities/sms_extracter/banks/index.dart';
import 'package:poolato/utilities/sms_extracter/detect_bank.dart';
import 'package:poolato/utilities/sms_extracter/helpers.dart';
import 'package:poolato/utilities/sms_extracter/native_entry.dart';
import 'package:poolato/utilities/sms_extracter/sms_extracter.dart';

List<String> samplesOf(String key) =>
    [for (final s in BANKS.firstWhere((bank) => bank['key'] == key)['smsSample'] as List) '$s'];

const _empty = {'type': null, 'date': null, 'time': null, 'amount': null};

// What each sample says: type, amount (ریال), date, time, and the account
// it shows (normalized, see normalizeAccountNumber) or null
const List<(String, int, String, int, String, String, String?)> _cases = [
  ('melli', 0, 'expense', 11475346, '1405/07/30', '08:34', '31005'),
  ('melli', 1, 'expense', 3011000, '1405/07/30', '08:31', '31005'),
  ('melli', 2, 'expense', 900000, '1405/07/30', '08:31', '91005'),
  ('melli', 3, 'income', 298934109, '1405/07/29', '20:20', '31005'),
  ('sepah', 0, 'expense', 5000000, '1405/07/20', '12:11', '210680218650761'),
  ('sepah', 1, 'income', 85000000, '1404/07/27', '09:33', '3130002365775'),
  ('mellat', 0, 'expense', 3011000, '1405/07/06', '18:12', '9885389910'),
  ('mellat', 1, 'income', 2000000, '1405/12/23', '18:12', '7550145559'),
  ('saderat', 0, 'expense', 5150000, '1404/08/11', '13:56', '65003'),
  ('saderat', 1, 'expense', 500000, '1405/07/29', '11:55', '93002'),
  ('saderat', 2, 'expense', 1160000, '1405/03/17', '19:02', '10000'),
  ('saderat', 3, 'income', 50000000, '1405/07/19', '17:32', '93002'),
  ('saderat', 4, 'expense', 30012800, '1405/03/17', '18:13', '10000'),
  ('saderat', 5, 'income', 34000000, '1405/02/21', '11:46', '10000'),
  ('tejarat', 0, 'expense', 1000000, '1405/07/30', '11:00', '142098466465'),
  ('tejarat', 1, 'expense', 900450, '1405/07/27', '22:39', '377818415912'),
  ('keshavarzi', 0, 'income', 14547800, '1405/07/30', '00:53', null),
  ('keshavarzi', 1, 'expense', 18000000, '1405/07/28', '20:57', null),
  ('keshavarzi', 2, 'expense', 2500000, '1405/07/28', '12:40', null),
  ('maskan', 0, 'income', 7500000, '1405/07/20', '12:02', '710059970297'),
  ('maskan', 1, 'expense', 7516000, '1405/07/20', '12:04', '710059970297'),
  ('maskan', 2, 'income', 110000, '1405/07/22', '19:53', '710059970297'),
  ('refah', 0, 'expense', 1490000, '1404/10/29', '09:16', '315631740'),
  ('refah', 1, 'income', 1100000, '1404/08/12', '10:12', '315631740'),
  ('eghtesad-novin', 0, 'expense', 850000, '1405/03/21', '10:09', '10180063216331'),
  ('pasargad', 0, 'income', 85000000, '1405/07/27', '09:25', '777888232304271'),
  ('saman', 0, 'expense', 11250000, '1405/04/11', '21:55', '213780050980641'),
  ('blu', 0, 'expense', 30000, '1404/09/10', '16:39', null),
  ('day', 0, 'expense', 2200000, '1405/03/28', '21:45', null),
  ('mehr', 1, 'expense', 901000, '1405/07/16', '10:47', '100326809042'),
  ('mehr', 2, 'income', 40000000, '1405/07/05', '23:29', '100326809042'),
  ('resalat', 0, 'income', 10300000, '1405/01/18', '05:37', '1091412071'),
  ('mehr-eghtesad', 0, 'expense', 187440000, '1404/08/04', '01:56', '301970012550959001'),
];

// OTP / confirmation samples that must not produce a transaction
const _ignoredCases = [('mehr', 0)];

const _texts = [
  (
    'Eghtesad Novin',
    '''
بانک اقتصاد نوین:
برداشت: 101-800-6321633-1 
-850,000ريال
مانده:49,621,448ريال
3/21-10:09
مرکزآواي نوين:02162740''',
    'expense',
    '1405/03/21',
    '10:09',
    850000,
  ),
  (
    'Dey',
    '''
-2,200,000
03/28-21:45
مانده 7,635,150
خريد''',
    'expense',
    '1405/03/28',
    '21:45',
    2200000,
  ),
  (
    'Saman',
    '''
بانك سامان
برداشت مبلغ 11,250,000 انتقال وجه
از  2137-800-5098064-1
مانده 503,043,500
1405/4/11
21:55:37''',
    'expense',
    '1405/04/11',
    '21:55',
    11250000,
  ),
  (
    'Resalat 1',
    '''
10.9141207.1
+10,300,000 
01/18_05:37
مانده: 28,875,327''',
    'income',
    '1405/01/18',
    '05:37',
    10300000,
  ),
  (
    'Resalat 2',
    '''
10.9141207.1
-650,000 
01/19_09:34
مانده: 21,216,327''',
    'expense',
    '1405/01/19',
    '09:34',
    650000,
  ),
];

void main() {
  // Jalaali 1405/07/30, so dates without a year resolve to 1405.
  setUp(() => smsExtractorNow = () => DateTime(2026, 10, 22, 12));
  tearDown(() => smsExtractorNow = DateTime.now);

  for (final (bankKey, index, type, amount, date, time, account) in _cases) {
    test('$bankKey sample #$index', () {
      final result = extractSmsMetadata(samplesOf(bankKey)[index], bankKey: bankKey);
      expect(result['extractor'], bankKey);
      expect(result['type'], type);
      expect(result['amount']['value'], amount);
      expect(result['amount']['currency'], 'ریال');
      expect(result['date']['value'], date);
      expect(result['time']['value'], time);
      expect(result['account'], account);
    });
  }

  for (final (bankKey, index) in _ignoredCases) {
    test('$bankKey sample #$index is ignored', () {
      expect(extractSmsMetadata(samplesOf(bankKey)[index], bankKey: bankKey), _empty);
    });
  }

  for (final (name, text, type, date, time, amount) in _texts) {
    test('$name without wallet info', () {
      final result = extractSmsMetadata(text);
      expect(result['type'], type);
      expect(result['date']['value'], date);
      expect(result['date']['parts'], {
        'year': date.split('/')[0],
        'month': date.split('/')[1],
        'day': date.split('/')[2],
      });
      expect(result['time']['value'], time);
      expect(result['amount']['value'], amount);
      expect(result['amount']['currency'], 'ریال');
    });
  }

  test('every bank with sms samples has a handler, and every sample a case', () {
    final covered = {
      for (final c in _cases) '${c.$1}#${c.$2}',
      for (final c in _ignoredCases) '${c.$1}#${c.$2}',
    };
    for (final bank in BANKS) {
      final samples = bank['smsSample'] as List? ?? const [];
      if (samples.isNotEmpty) expect(bankHandlersByKey, contains(bank['key']));
      for (var i = 0; i < samples.length; i++) {
        expect(covered, contains('${bank['key']}#$i'));
      }
    }
  });

  test('detects bank from card number', () {
    expect(extractSmsMetadata(samplesOf('mellat')[0], cardNumber: '6104-3377-1234-5678')['extractor'], 'mellat');
  });

  test('detects bank from sms text when wallet has no bank info', () {
    for (final key in ['tejarat', 'refah', 'blu']) {
      expect(extractSmsMetadata(samplesOf(key)[0])['extractor'], key);
    }
  });

  test('a bank signature never claims another bank sample', () {
    for (final bank in BANKS) {
      for (final sample in bank['smsSample'] as List) {
        // null when the sample is ignored (e.g. otp)
        expect([bank['key'], 'fallback', null], contains(extractSmsMetadata(sample)['extractor']));
      }
    }
  });

  test('prefers the longest card prefix', () {
    expect(detectBankByCardNumber('6219861234567890'), 'blu');
    expect(detectBankByCardNumber('6219869234567890'), 'saman');
  });

  test('uses fallback when the bank has no handler', () {
    final result = extractSmsMetadata(samplesOf('day')[0], bankKey: 'parsian');
    expect(result['bankKey'], 'parsian');
    expect(result['extractor'], 'fallback');
    expect(result['type'], 'expense');
    expect(result['amount']['value'], 2200000);
  });

  test('uses fallback when the sms does not fit the bank template', () {
    final result = extractSmsMetadata(samplesOf('day')[0], bankKey: 'melli');
    expect(result['extractor'], 'fallback');
    expect(result['amount']['value'], 2200000);
  });

  group('picks the wallet by account number', () {
    final melliSms = samplesOf('melli')[0]; // حساب:31005
    final withAccount = <String, dynamic>{'id': 'a', 'bankKey': 'melli', 'accountNumber': '0101231005'};
    final otherAccount = <String, dynamic>{'id': 'b', 'bankKey': 'melli', 'accountNumber': '0109991234'};
    final withoutAccount = <String, dynamic>{'id': 'c', 'bankKey': 'melli', 'accountNumber': ''};

    test('a wallet whose account is in the sms wins', () {
      expect(pickSmsWallet(melliSms, [withoutAccount, otherAccount, withAccount]), same(withAccount));
    });

    test('a wallet without account number takes another account', () {
      expect(pickSmsWallet(melliSms, [otherAccount, withoutAccount]), same(withoutAccount));
    });

    test('no wallet when every wallet has another account', () {
      expect(pickSmsWallet(melliSms, [otherAccount]), isNull);
    });

    test('the account shown in the sms may be typed alone', () {
      final typedAsShown = <String, dynamic>{'bankKey': 'melli', 'accountNumber': '۳۱۰۰۵'};
      expect(pickSmsWallet(melliSms, [typedAsShown]), same(typedAsShown));
    });

    test('dashes and leading zeros are ignored', () {
      final saman = <String, dynamic>{'bankKey': 'saman', 'accountNumber': '2137 800 5098064 1'};
      final tejarat = <String, dynamic>{'bankKey': 'tejarat', 'accountNumber': '142098466465'};
      expect(pickSmsWallet(samplesOf('saman')[0], [saman]), same(saman));
      expect(pickSmsWallet(samplesOf('tejarat')[0], [tejarat]), same(tejarat));
    });

    test('a wallet with account number takes sms that show no account', () {
      final blu = <String, dynamic>{'bankKey': 'blu', 'accountNumber': '123456789'};
      expect(pickSmsWallet(samplesOf('blu')[0], [blu]), same(blu));
    });

    test('native entry gives an empty result for another account', () {
      final context = jsonEncode({'wallets': [otherAccount]});
      expect(jsonDecode(extractToJson(melliSms, context)), _empty);
      final matching = jsonDecode(extractToJson(melliSms, jsonEncode({'wallets': [otherAccount, withAccount]})));
      expect(matching['extractor'], 'melli');
      expect(matching['account'], '31005');
      // no context at all: the text alone
      expect(jsonDecode(extractToJson(melliSms, null))['extractor'], 'melli');
    });
  });

  test('ignores otp messages', () {
    expect(extractSmsMetadata('بانک ملی ایران\nرمز پویا: 123456', bankKey: 'melli'), _empty);
  });
}
