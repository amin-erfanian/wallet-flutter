// Port of utilities/persian-to-english-digits.utilities.js
const String _persian = '۰۱۲۳۴۵۶۷۸۹';

String persianToEnglishDigits(String value) =>
    value.replaceAllMapped(RegExp('[۰-۹]'), (m) => _persian.indexOf(m[0]!).toString());

String englishToPersianDigits(String value) =>
    value.replaceAllMapped(RegExp('[0-9]'), (m) => _persian[int.parse(m[0]!)]);
