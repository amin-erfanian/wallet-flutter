// Port of plugins/vee-validate (custom rules + the built-in rules the app uses,
// with the @vee-validate/i18n 'fa' messages). A rule returns null when valid,
// otherwise the error message. `validate(value, 'required|phoneNumber', label)`
// takes the same rule strings the Vue views used with useField.

const _nationalCodeDefaultError = 'کد ملی معتبر نیست ';

String? persianCharacter(String value) =>
    RegExp(r'^[؀-ۿ\s]+$').hasMatch(value) ? null : 'لطفا اطلاعات را به فارسی وارد نمایید';

String? nationalCode(String code) {
  if (code.length != 10) return _nationalCodeDefaultError;
  if (RegExp(r'^(\d)\1{9}$').hasMatch(code)) return _nationalCodeDefaultError;
  final digits = code.split('').map(int.tryParse).toList();
  if (digits.contains(null)) return _nationalCodeDefaultError;
  final c = digits[9]!;
  var n = 0;
  for (var i = 0; i < 9; i++) {
    n += digits[i]! * (10 - i);
  }
  final r = n % 11;
  if ((r == 0 && r == c) || (r == 1 && c == 1) || (r > 1 && c == 11 - r)) return null;
  return _nationalCodeDefaultError;
}

String? phoneNumber(String? value) {
  if (value == null || value.isEmpty) return null;
  return RegExp(r'^09\d{9}$').hasMatch(value) ? null : 'شماره تلفن باید 11 رقم بوده و با 09 شروع شود';
}

String? confirmPassword(String value, String target) =>
    value == target ? null : 'تکرار رمز عبور باید مطابقت داشته باشد';

String? customRequired(Object? value, String label) {
  final error = '$label الزامی است';
  if (value == null) return error;
  if (value is List && value.isEmpty) return error;
  if (value is String && value.trim().isEmpty) return error;
  return null;
}

String? customMin(String value, int min, String label) =>
    value.trim().length < min ? '$label نباید کوچکتر از $min حرف باشد' : null;

String? passwordEnglish(String value) =>
    RegExp(r'[؀-ۿݐ-ݿﭐ-﯏ﹰ-﻿]').hasMatch(value)
        ? 'لطفاً فقط از حروف و نماد انگلیسی استفاده کنید'
        : null;

String? investmentAmount(String value) =>
    RegExp(r'^[0-9]+$').hasMatch(value) ? null : 'لطفا مبلغ را به عدد وارد کنید';

String? numberReceipt(String value) =>
    RegExp(r'^[0-9/\-.]*$').hasMatch(value) ? null : 'کاراکترهای مجاز - / .';

final RegExp _email = RegExp(
  r"^(?!\.)(?!.*\.\.)([A-Z0-9_'+\-\.]*)[A-Z0-9_+-]@([A-Z0-9][A-Z0-9\-]*\.)+[A-Z]{2,}$",
  caseSensitive: false,
);

// ---- built-in rules (vee-validate 'fa' messages) ----
String? _required(Object? v, String field) {
  final empty = v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);
  return empty ? '$field الزامی است' : null;
}

/// Validates [value] against a rule string like 'required|phoneNumber|customMin:4'.
/// [params] supplies targets for rules such as confirmPassword.
String? validate(String? value, String rules, String label, {Map<String, String> params = const {}}) {
  final v = value ?? '';
  for (final rule in rules.split('|')) {
    final parts = rule.split(':');
    final name = parts.first;
    final arg = parts.length > 1 ? parts[1] : null;
    final String? error = switch (name) {
      'required' => _required(value, label),
      'phoneNumber' => phoneNumber(v),
      'passwordEnglish' => passwordEnglish(v),
      'customMin' => customMin(v, int.parse(arg!), label),
      'email' => v.isEmpty || _email.hasMatch(v) ? null : '$label باید یک پست الکترونیک معتبر باشد',
      'min' => v.length < int.parse(arg!) ? '$label باید حداقل $arg کارکتر باشد' : null,
      'max' => v.length > int.parse(arg!) ? '$label نباید بیشتر از $arg کارکتر باشد' : null,
      'numeric' => v.isEmpty || RegExp(r'^[0-9]+$').hasMatch(v) ? null : '$label فقط می تواند عددی باشد',
      'digits' => RegExp('^[0-9]{$arg}\$').hasMatch(v) ? null : '$label باید یک مقدار عددی و دقیقاً $arg رقم باشد',
      'length' => v.length == int.parse(arg!) ? null : '$label باید دقیقا $arg کاراکتر باشد',
      'confirmPassword' => confirmPassword(v, params[arg] ?? arg ?? ''),
      'persianCharacter' => persianCharacter(v),
      'nationalCode' => nationalCode(v),
      'investmentAmount' => investmentAmount(v),
      'numberReceipt' => numberReceipt(v),
      _ => throw ArgumentError('Unknown validation rule $name'),
    };
    if (error != null) return error;
  }
  return null;
}
