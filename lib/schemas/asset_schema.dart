// Ports of schemas/asset-schema.js, asset-transaction-schema copy.js and
// custom-asset-value-schema.js (yup): each throws a [SchemaValidationError]
// with the message of the first failing field.
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateAsset(Map<String, dynamic> asset) {
  if (_missing(asset['id'])) throw const SchemaValidationError('Id is required!');
  if (_missing(asset['key'])) throw const SchemaValidationError('Key is required!');
  if (_missing(asset['count'])) throw const SchemaValidationError('Count is required!');
}

void validateAssetTransaction(Map<String, dynamic> transaction) {
  if (_missing(transaction['type'])) throw const SchemaValidationError('Type is required.');
  if (!const ['buy', 'sell'].contains(transaction['type'])) {
    throw const SchemaValidationError('Type must be either "buy" or "sell"');
  }
  if (transaction['size'] == null) throw const SchemaValidationError('مقدار دارایی الزامیست.');
  final size = jsNumber(transaction['size']);
  if (size.isNaN) throw const SchemaValidationError('مقدار دارایی باید عدد باشد.');
  if (size <= 0) throw const SchemaValidationError('مقدار دارایی نمی‌تواند صفر باشد.');
  if (_missing(transaction['assetValueKey'])) {
    throw const SchemaValidationError('انتخاب نوع دارایی الزامیست.');
  }
  if (_missing(transaction['date'])) throw const SchemaValidationError('انتخاب تاریخ الزامیست.');
}

void validateCustomAssetValue(Map<String, dynamic> value) {
  if (_missing(value['name'])) throw const SchemaValidationError('نام دارایی دلخواه الزامیست.');
  if (_missing(value['key'])) throw const SchemaValidationError('Key is required!');
}
