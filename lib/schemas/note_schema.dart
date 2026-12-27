// Port of schemas/note-schema.js (yup): throws a [SchemaValidationError]
// with the message of the first failing field.
import '../constants/note.dart';
import 'category_schema.dart' show SchemaValidationError;

export 'category_schema.dart' show SchemaValidationError;

bool _missing(Object? v) => v == null || (v is String && v.isEmpty);

void validateNote(Map<String, dynamic> note) {
  if (_missing(note['id'])) throw const SchemaValidationError('Id is required!');
  if (_missing(note['text'])) throw const SchemaValidationError('متن یادداشت الزامیست.');
  if (_missing(note['due'])) throw const SchemaValidationError('تاریخ سررسید الزامیست.');
  for (final (field, values) in [
    ('status', NOTE_STATUSES.values),
    ('priority', NOTE_PRIORITIES.values),
  ]) {
    if (note[field] != null && !values.contains(note[field])) {
      throw SchemaValidationError('$field must be one of the following values: ${values.join(', ')}');
    }
  }
}
