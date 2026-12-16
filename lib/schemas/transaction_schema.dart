// Ports of schemas/transaction-schema.js and schemas/transfer-schema.js (yup).
// The validators throw a [SchemaValidationError] with the yup message, like
// `schema.validate()`. yup casts before it checks: a numeric string passes
// `number()`, a number passes `string()`; `required()` rejects null,
// undefined and ''. Fields with a `.default()` may be missing.
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

/// `number().required(..).typeError(..).min(1, ..)` of both schemas.
void _validateAmount(Object? amount) {
  if (amount == null) throw const SchemaValidationError('مبلغ تراکنش الزامیست.');
  final isNumber = amount is num
      ? !amount.isNaN
      : amount is String && amount.trim().isNotEmpty && !jsNumber(amount).isNaN;
  if (!isNumber) throw const SchemaValidationError('مبلغ تراکنش باید عدد باشد.');
  if (jsNumber(amount) < 1) throw const SchemaValidationError('مبلغ تراکنش نمی‌تواند صفر باشد.');
}

void validateTransaction(Map<String, dynamic> transaction) {
  final type = transaction['type'];
  if (_missing(type)) throw const SchemaValidationError('Type is required.');
  if (!['income', 'expense', 'transfer'].contains(type)) {
    throw const SchemaValidationError('Type must be either "income" or "expense" or "transfer"');
  }
  _validateAmount(transaction['amount']);
  if (_missing(transaction['category'])) throw const SchemaValidationError('انتخاب دسته‌بندی الزامیست.');
  if (_missing(transaction['resource'])) throw const SchemaValidationError('انتخاب کیف پول الزامیست.');
  if (_missing(transaction['date'])) throw const SchemaValidationError('انتخاب تاریخ الزامیست.');
}

void validateTransfer(Map<String, dynamic> transfer) {
  if (_missing(transfer['type'])) throw const SchemaValidationError('type is a required field');
  _validateAmount(transfer['amount']);
  if (_missing(transfer['resource'])) throw const SchemaValidationError('انتخاب مبدا الزامیست.');
  if (_missing(transfer['destination'])) throw const SchemaValidationError('انتخاب مقصد الزامیست.');
  if (_missing(transfer['date'])) throw const SchemaValidationError('انتخاب تاریخ الزامیست.');
}
