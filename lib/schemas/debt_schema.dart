// Port of schemas/debt-schema.js (yup). [validateDebt] throws a
// [SchemaValidationError] with the message of the first failing field.
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateDebt(Map<String, dynamic> debt) {
  if (_missing(debt['contact'])) throw const SchemaValidationError('مخاطب بدهی یا طلب الزامیست.');

  final amount = debt['amount'];
  if (amount == null) throw const SchemaValidationError('مبلغ بدهی یا طلب الزامیست.');
  final n = amount is num ? amount.toDouble() : (amount is String && amount.trim().isNotEmpty ? jsNumber(amount) : double.nan);
  if (n.isNaN) throw const SchemaValidationError('مبلغ بدهی یا طلب باید عدد باشد.');
  if (n < 1) throw const SchemaValidationError('مبلغ بدهی یا طلب نمی‌تواند صفر باشد.');

  if (_missing(debt['currency'])) throw const SchemaValidationError('واحد پولی الزامیست');

  final type = debt['type'];
  if (type != null && type != 'claim' && type != 'debt') {
    throw const SchemaValidationError('Type must be either "claim" or "debt"');
  }
  if (_missing(type)) throw const SchemaValidationError('Type is required.');
}
