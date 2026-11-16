// Port of utilities/remove-date-padding.utilities.js.
String removeDatePadding(String date) =>
    date.split('/').map((part) => '${int.tryParse(part) ?? 'NaN'}').join('/');
