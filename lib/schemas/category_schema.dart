// Port of schemas/category-schema.js (yup). `validate` throws a
// [SchemaValidationError] with the yup message, like `schema.validate()`.
// yup `string().required()` rejects null, undefined and ''.

import '../utilities/user_facing_error.dart';

// isUserFacing: the store toasts the message before rethrowing it
class SchemaValidationError implements Exception, UserFacingError {
  const SchemaValidationError(this.message);

  final String message;

  @override
  String toString() => message;
}

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateCategory(Map<String, dynamic> category) {
  if (_missing(category['name'])) {
    throw const SchemaValidationError('نام دسته‌بندی الزامیست.');
  }
  final type = category['type'];
  if (_missing(type)) {
    throw const SchemaValidationError('Type is required.');
  }
  if (!['income', 'expense', 'transfer'].contains(type)) {
    throw const SchemaValidationError(
        'Type must be either "income" or "expense" or "transfer"');
  }
  if (_missing(category['icon'])) {
    throw const SchemaValidationError('Icon is required.');
  }
  if (_missing(category['color'])) {
    throw const SchemaValidationError('Color is required.');
  }
}
