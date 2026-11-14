import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/utilities/data_convertor_utilities.dart';

void main() {
  test('formatNumberWithCommas matches the JS version', () {
    expect(formatNumberWithCommas(1234567), '1,234,567');
    expect(formatNumberWithCommas(1234567.0), '1,234,567');
    expect(formatNumberWithCommas('1,234.5678'), '1,234.56');
    expect(formatNumberWithCommas('12.'), '12.');
    expect(formatNumberWithCommas(null), '');
    expect(formatNumberWithCommas(''), '');
    expect(formatNumberWithCommas(1000.5, 0), '1,000');
  });

  test('asset and price formatting', () {
    expect(formatAssetSize(0.1 + 0.2), '0.3');
    expect(formatAssetSize(12345.000123456), '12,345.00012346');
    expect(formatWholeAmount(1999.99), '1,999');
    expect(formatUnitPrice(0.000012345678), '0.00001235');
    expect(formatUnitPrice(1234.567), '1,234.57');
  });
}
