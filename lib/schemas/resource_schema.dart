// Port of schemas/resource-schema.js (yup). [validateResource] throws a
// [SchemaValidationError] with the yup message, like `schema.validate()`;
// [isValidResource] is `schema.isValid()`.
//
// yup casts before it checks: a numeric string passes `number()`, a number
// passes `string()`. `required()` rejects null, undefined and ''. Fields with
// a `.default()` (type, smsReadingEnabled, …) may be missing.
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateResource(Map<String, dynamic> resource) {
  if (_missing(resource['id'])) {
    throw const SchemaValidationError('Id is required!');
  }
  if (_missing(resource['name'])) {
    throw const SchemaValidationError('نام کیف پول الزامیست.');
  }

  final balance = resource['currentBalance'];
  if (balance == null) {
    throw const SchemaValidationError('موجودی کیف پول الزامیست.');
  }
  // number(): NaN, '' and non-numeric strings fail the type check
  final isNumber = balance is num
      ? !balance.isNaN
      : balance is String && balance.trim().isNotEmpty && !jsNumber(balance).isNaN;
  if (!isNumber) {
    throw const SchemaValidationError('موجودی کیف پول باید عدد باشد.');
  }

  if (_missing(resource['currency'])) {
    throw const SchemaValidationError('واحد پولی کیف پول الزامیست.');
  }

  final type = resource['type'];
  if (type != null && !['bank', 'cash', 'credit'].contains(type)) {
    throw const SchemaValidationError('Unknown wallet type');
  }

  final smsPhoneNumbers = resource['smsPhoneNumbers'];
  if (smsPhoneNumbers != null && smsPhoneNumbers is! List) {
    throw const SchemaValidationError('smsPhoneNumbers must be a `array` type');
  }

  if (_missing(resource['icon'])) {
    throw const SchemaValidationError('Icon is required.');
  }
  if (_missing(resource['color'])) {
    throw const SchemaValidationError('Color is required.');
  }

  // a credit wallet's service, limits, settlement days and what was owed
  // when it was added
  if (type == 'credit') {
    final credit = resource['credit'];
    if (credit is! Map ||
        credit['settlement'] == null ||
        (credit['monthly'] == null && credit['installment'] == null)) {
      throw const SchemaValidationError('مشخصات کیف اعتباری کامل نیست.');
    }
  }
}

bool isValidResource(Map<String, dynamic> resource) {
  try {
    validateResource(resource);
    return true;
  } on SchemaValidationError {
    return false;
  }
}
