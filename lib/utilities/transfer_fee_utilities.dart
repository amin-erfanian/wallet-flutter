// ignore_for_file: constant_identifier_names
// Port of utilities/transfer-fee.utilities.js.
typedef TransferFeeType = ({String key, String label});

const List<TransferFeeType> TRANSFER_FEE_TYPES = [
  (key: 'card', label: 'کارت به کارت'),
  (key: 'pol', label: 'پل'),
  (key: 'paya', label: 'پایا'),
  (key: 'satna', label: 'ساتنا'),
];

/// Fees are set in toman: a rial amount is converted to toman and its fee back.
int calculateTransferFee(String type, num amount, [String currency = 'تومان']) {
  if (currency != 'تومان' && currency != 'ریال') return 0;

  final isRial = currency == 'ریال';
  final tomanAmount = amount / (isRial ? 10 : 1);

  num fee;
  switch (type.toLowerCase()) {
    // 1,100 up to one million, plus 350 for each started million above it,
    // capped at 6,000
    case 'card':
      fee = (1100 + ((tomanAmount - 1000000).clamp(0, double.infinity) / 1000000).ceil() * 350).clamp(0, 6000);
    // 0.01%, between 400 and 12,000 (CBI 1405 table: 4,000 to 120,000 rial)
    case 'paya':
      fee = (tomanAmount * 0.0001).clamp(400, 12000);
    // 0.02%, capped at 50,000. Satna starts at 200 million, so 40,000 at least
    case 'satna':
      fee = (tomanAmount * 0.0002).clamp(40000, 50000);
    // 0.02%, at least 800
    case 'pol':
      fee = tomanAmount * 0.0002 < 800 ? 800 : tomanAmount * 0.0002;
    default:
      throw ArgumentError("Unsupported transfer type. Use 'card', 'paya', 'satna', or 'pol'.");
  }

  if (isRial) fee = fee * 10;
  // Math.round: halves go up
  return (fee + 0.5).floor();
}
