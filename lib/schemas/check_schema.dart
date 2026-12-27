// Port of schemas/check-schema.js (yup): throws a [SchemaValidationError]
// with the message of the first failing field.
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateCheck(Map<String, dynamic> check) {
  if (_missing(check['id'])) throw const SchemaValidationError('Id is required!');
  if (_missing(check['type'])) throw const SchemaValidationError('Type is required!');
  if (_missing(check['currency'])) throw const SchemaValidationError('Currency is required!');
  if (check['amount'] == null) throw const SchemaValidationError('مبلغ چک الزامیست.');
  final amount = jsNumber(check['amount']);
  if (amount.isNaN) throw const SchemaValidationError('مبلغ چک باید عدد باشد.');
  if (amount <= 0) throw const SchemaValidationError('مبلغ چک نمی‌تواند صفر باشد.');
  if (_missing(check['bank'])) throw const SchemaValidationError('انتخاب بانک الزامیست.');
  if (_missing(check['status'])) throw const SchemaValidationError('انتخاب وضعیت چک الزامیست.');
  if (_missing(check['idNumber'])) throw const SchemaValidationError('شماره چک الزامیست.');
  if (_missing(check['due'])) throw const SchemaValidationError('تاریخ سررسید چک الزامیست.');
}
