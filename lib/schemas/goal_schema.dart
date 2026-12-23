// Ports of schemas/goal-schema.js and schemas/goal-entry-schema.js (yup).
// [validateGoal] / [validateGoalEntry] throw a [SchemaValidationError] with
// the yup message, like `schema.validate()`. Messages without a custom text
// are yup's defaults.
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

/// yup number(): NaN, '' and non-numeric strings fail the type check;
/// null/undefined are left to required(). Returns the cast value.
num? _number(Object? v, String typeError) {
  if (v == null) return null;
  final n = v is num ? v.toDouble() : (v is String && v.trim().isNotEmpty ? jsNumber(v) : double.nan);
  if (n.isNaN) throw SchemaValidationError(typeError);
  return n;
}

void validateGoal(Map<String, dynamic> goal) {
  if (_missing(goal['id'])) throw const SchemaValidationError('Id is required!');

  // string().trim().required()
  final title = goal['title'];
  if (title == null || (title is String && title.trim().isEmpty)) {
    throw const SchemaValidationError('عنوان هدف الزامیست.');
  }

  final target = _number(goal['targetAmount'], 'مبلغ مورد نیاز الزامیست.');
  if (target == null) throw const SchemaValidationError('مبلغ مورد نیاز الزامیست.');
  if (!(target > 0)) throw const SchemaValidationError('مبلغ مورد نیاز باید بیشتر از صفر باشد.');

  final saved = _number(goal['savedAmount'], 'savedAmount must be a `number` type, but the final value was: `NaN`.');
  if (saved != null && saved < 0) {
    throw const SchemaValidationError('savedAmount must be greater than or equal to 0');
  }

  if (_missing(goal['currency'])) throw const SchemaValidationError('واحد پولی الزامیست.');
  if (_missing(goal['date'])) throw const SchemaValidationError('تاریخ هدف الزامیست.');
}

void validateGoalEntry(Map<String, dynamic> entry) {
  if (_missing(entry['id'])) throw const SchemaValidationError('Id is required!');
  if (_missing(entry['goal'])) throw const SchemaValidationError('Goal is required!');

  final type = entry['type'];
  if (type != null && !['set', 'unset'].contains(type)) {
    throw const SchemaValidationError('type must be one of the following values: set, unset');
  }
  if (_missing(type)) throw const SchemaValidationError('type is a required field');

  final sourceType = entry['sourceType'];
  if (sourceType != null && !['resource', 'asset'].contains(sourceType)) {
    throw const SchemaValidationError('sourceType must be one of the following values: resource, asset');
  }
  if (_missing(sourceType)) throw const SchemaValidationError('کیف پول یا دارایی را انتخاب کنید.');
  if (_missing(entry['source'])) throw const SchemaValidationError('کیف پول یا دارایی را انتخاب کنید.');

  final amount = _number(entry['amount'], 'مقدار الزامیست.');
  if (amount == null) throw const SchemaValidationError('مقدار الزامیست.');
  if (!(amount > 0)) throw const SchemaValidationError('مقدار باید بیشتر از صفر باشد.');

  if (_missing(entry['date'])) throw const SchemaValidationError('تاریخ الزامیست.');
}
