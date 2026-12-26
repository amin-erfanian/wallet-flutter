// Port of schemas/loan-schema.js (yup). [validateLoan] throws a
// [SchemaValidationError] with the yup message of the first failing field,
// in the schema's order, like `loanSchema.validate()`. Messages without a
// custom text are yup's defaults.
import '../constants/loan.dart';
import '../utilities/js_values.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

/// yup number(): NaN, '' and non-numeric strings fail the type check;
/// null/undefined are left to required().
num? _number(Object? v, String typeError) {
  if (v == null) return null;
  final n = v is num ? v.toDouble() : (v is String && v.trim().isNotEmpty ? jsNumber(v) : double.nan);
  if (n.isNaN) throw SchemaValidationError(typeError);
  return n;
}

void validateLoan(Map<String, dynamic> loan) {
  if (_missing(loan['id'])) throw const SchemaValidationError('Id is required!');
  if (_missing(loan['title'])) throw const SchemaValidationError('عنوان تسهیلات الزامیست.');
  if (_missing(loan['amount'])) throw const SchemaValidationError('مبلغ اقساط الزامیست.');

  final count = _number(loan['totalPaymentsCount'], 'تعداد اقساط تسهیلات باید عدد باشد.');
  if (count == null) throw const SchemaValidationError('تعداد اقساط تسهیلات الزامیست.');
  if (count != count.truncateToDouble()) throw const SchemaValidationError('تعداد اقساط تسهیلات باید عدد صحیح باشد.');
  if (count < 1) throw const SchemaValidationError('تعداد اقساط تسهیلات باید حداقل ۱ باشد.');

  if (_missing(loan['firstPayDate'])) throw const SchemaValidationError('تاریخ اولین قسط الزامیست.');
  if (_missing(loan['currency'])) throw const SchemaValidationError('واحد پولی تسهیلات الزامیست.');

  final paymentPeriod = loan['paymentPeriod'];
  if (paymentPeriod is! Map) throw const SchemaValidationError('paymentPeriod object is not defined.');
  final every = _number(paymentPeriod['every'],
      'paymentPeriod.every must be a `number` type, but the final value was: `NaN`.');
  if (every == null) throw const SchemaValidationError('انتخاب تکرار بازه زمانی الزامیست.');
  if (every != every.truncateToDouble()) throw const SchemaValidationError('تکرار اقساط باید عدد صحیح باشد.');
  if (every < 1) throw const SchemaValidationError('تکرار اقساط باید حداقل ۱ باشد.');
  final period = paymentPeriod['period'];
  if (period is! Map) throw const SchemaValidationError('payment period is not defined.');
  if (_missing(period['name'])) throw const SchemaValidationError('انتخاب بازه زمانی الزامیست.');
  if (_missing(period['value'])) throw const SchemaValidationError('انتخاب بازه زمانی الزامیست.');
  if (!PAYMENT_PERIODS.any((p) => p['value'] == period['value'])) {
    throw const SchemaValidationError('بازه زمانی اقساط معتبر نیست.');
  }

  final paid = loan['paidPayments'];
  if (paid == null) throw const SchemaValidationError('paidPayments is not defined!');
  if (paid is! List) {
    throw const SchemaValidationError('paidPayments must be a `array` type, but the final value was: `null`.');
  }

  if (_missing(loan['icon'])) throw const SchemaValidationError('Icon is required.');
  if (_missing(loan['color'])) throw const SchemaValidationError('Color is required.');

  // Added with the new loan form; loans saved before have none of these
  final direction = loan['direction'];
  if (direction != null && !LOAN_DIRECTIONS.contains(direction)) {
    throw SchemaValidationError('direction must be one of the following values: ${LOAN_DIRECTIONS.join(', ')}');
  }
  final counterparty = loan['counterparty'];
  if (counterparty is Map) {
    if (_missing(counterparty['type'])) throw const SchemaValidationError('counterparty.type is a required field');
    if (counterparty['type'] != 'bank') {
      throw const SchemaValidationError('counterparty.type must be one of the following values: bank');
    }
    if (_missing(counterparty['key'])) throw const SchemaValidationError('counterparty.key is a required field');
  }
  final installments = loan['installments'];
  if (installments is List) {
    for (var i = 0; i < installments.length; i++) {
      final detail = installments[i];
      final number = detail is Map ? detail['number'] : null;
      if (number == null) throw SchemaValidationError('installments[$i].number is a required field');
      final n = _number(number, 'installments[$i].number must be a `number` type, but the final value was: `NaN`.')!;
      if (n != n.truncateToDouble()) throw SchemaValidationError('installments[$i].number must be an integer');
      if (n < 1) throw SchemaValidationError('installments[$i].number must be greater than or equal to 1');
    }
  }
}
