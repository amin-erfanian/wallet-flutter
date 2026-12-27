// Port of utilities/sms-extracter/banks/index.js.
import '../helpers.dart';
import 'blu.dart';
import 'day.dart';
import 'eghtesad_novin.dart';
import 'keshavarzi.dart';
import 'maskan.dart';
import 'mehr.dart';
import 'mehr_eghtesad.dart';
import 'mellat.dart';
import 'melli.dart';
import 'pasargad.dart';
import 'refah.dart';
import 'resalat.dart';
import 'saderat.dart';
import 'saman.dart';
import 'sepah.dart';
import 'tejarat.dart';

// To support a new bank: add its samples to constants/banks.dart, create a
// handler here with the same `key`, and register it below. Give it
// `accountPatterns` (named group `account`) when its SMS show the account
// number, so wallets with an account number only take their own SMS.
final List<BankSmsHandler> bankHandlers = [
  melli,
  sepah,
  mellat,
  saderat,
  tejarat,
  keshavarzi,
  maskan,
  eghtesadNovin,
  pasargad,
  saman,
  day,
  resalat,
  refah,
  blu,
  mehrEghtesad,
  mehr,
];

final Map<String, BankSmsHandler> bankHandlersByKey = {
  for (final handler in bankHandlers) handler.key: handler,
};
