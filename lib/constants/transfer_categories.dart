// Port of constants/transfer-categories.js.
// What transfers count as in the statistics: money given to a contact or paid
// as a fee leaves the wallets like an expense, money received from a contact
// adds to them like an income. They are only shown in the statistics and the
// filters, never saved or picked for a transaction.
// ignore_for_file: constant_identifier_names

const Map<String, dynamic> TO_CONTACT = {
  'id': 'transfer-to-contact',
  'name': 'انتقال به مخاطب',
  'type': 'expense',
  'icon': 'money-send',
  'color': 'honeydew',
};

const Map<String, dynamic> FROM_CONTACT = {
  'id': 'transfer-from-contact',
  'name': 'دریافت از مخاطب',
  'type': 'income',
  'icon': 'money-receive',
  'color': 'honeydew',
};

const Map<String, dynamic> TRANSFER_FEE = {
  'id': 'transfer-fee',
  'name': 'کارمزد انتقال',
  'type': 'expense',
  'icon': 'receipt',
  'color': 'pale-turquoise',
};

const List<Map<String, dynamic>> TRANSFER_CATEGORIES = [TO_CONTACT, FROM_CONTACT, TRANSFER_FEE];

/// the ones the user can filter by
const List<Map<String, dynamic>> CONTACT_TRANSFER_CATEGORIES = [TO_CONTACT, FROM_CONTACT];
