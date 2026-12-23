// Port of schemas/budget-schema.js (yup). [validateBudget] throws a
// [SchemaValidationError] with the yup message, like `schema.validate()`.
// yup `string()` casts a number, so a numeric amount passes.
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateBudget(Map<String, dynamic> budget) {
  if (_missing(budget['id'])) throw const SchemaValidationError('Id is required!');
  if (_missing(budget['amount'])) throw const SchemaValidationError('مبلغ بودجه الزامیست.');
  if (_missing(budget['category'])) throw const SchemaValidationError('انتخاب دسته‌بندی الزامیست.');
  if (_missing(budget['currency'])) throw const SchemaValidationError('واحد پولی بودجه الزامیست.');
  if (_missing(budget['type'])) throw const SchemaValidationError('Type is not defined.');
  final date = budget['date'];
  if (date is! Map) throw const SchemaValidationError('Date object is not defined.');
  if (_missing(date['from'])) throw const SchemaValidationError('Date from is not defined.');
  if (_missing(date['to'])) throw const SchemaValidationError('Date to is not defined.');
}
