// Port of client/src/test/transfer-parts.test.js
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/utilities/transaction_balance_utilities.dart';

const wallet = {'id': 'wallet-a', 'name': 'بانک'};
const contact = {'id': 'phone:0912', 'name': 'علی', 'phone': '0912'};

Map<String, dynamic> transfer([Map<String, dynamic> fields = const {}]) => {
      'type': 'transfer',
      'amount': 1000,
      'resource': wallet,
      'resourceType': 'wallet',
      'destination': {'id': 'wallet-b'},
      'destinationType': 'wallet',
      ...fields,
    };

List<Object> partsOf(Map<String, dynamic> t) =>
    [for (final part in getTransferParts(t)) [part.category['id'], part.amount]];

void main() {
  test('between wallets nothing, only its fee', () {
    expect(partsOf(transfer()), isEmpty);
    final withFee = transfer({'hasCommission': true, 'commissionAmount': '1,100'});
    expect(partsOf(withFee), [
      ['transfer-fee', 1100],
    ]);
    expect(getTransferBalanceChange(withFee), -1100);
    expect(getTransferContact(withFee), isNull);
  });

  test('to a contact an expense, apart from its fee', () {
    final given = transfer({
      'destination': contact,
      'destinationType': 'contact',
      'hasCommission': true,
      'commissionAmount': '50',
    });
    expect(partsOf(given), [
      ['transfer-to-contact', 1000],
      ['transfer-fee', 50],
    ]);
    expect(getTransferBalanceChange(given), -1050);
    expect(getTransferContact(given), contact);
  });

  test('from a contact an income, whose fee the user did not pay', () {
    final received = transfer({
      'resource': contact,
      // older ones don't have the type saved
      'resourceType': null,
      'hasCommission': true,
      'commissionAmount': '50',
    });
    expect(partsOf(received), [
      ['transfer-from-contact', 1000],
    ]);
    expect(getTransferBalanceChange(received), 1000);
    expect(getTransferContact(received), contact);
  });
}
