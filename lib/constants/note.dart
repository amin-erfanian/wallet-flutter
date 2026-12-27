// Port of constants/note.js.
// ignore_for_file: constant_identifier_names

const NOTE_STATUSES = {
  'TODO': 'todo',
  'DONE': 'done',
};

const NOTE_STATUS_MAPPER = {
  'todo': 'انجام نشده',
  'done': 'انجام شده',
};

/// Highest first. Each one's colour is `palette.notePriority(key)`.
const NOTE_PRIORITIES = {
  'HIGH': 'high',
  'MEDIUM': 'medium',
  'LOW': 'low',
  'NONE': 'none',
};

const NOTE_PRIORITY_MAPPER = {
  'high': 'زیاد',
  'medium': 'متوسط',
  'low': 'کم',
  'none': 'بدون اولویت',
};

/// lower comes first when sorting by priority
const NOTE_PRIORITY_RANK = {
  'high': 0,
  'medium': 1,
  'low': 2,
  'none': 3,
};

const NOTE_SORT_MODES = {
  // by due date, grouped under each date
  'DATE': 'date',
  'PRIORITY': 'priority',
  // by the notes' index, which the user sets by dragging
  'CUSTOM': 'custom',
};

const NOTE_SORT_MODE_KEY = 'note-sort-mode';

/// Notes saved before status and priority existed don't have them.
Map<String, dynamic> withNoteDefaults(Map<String, dynamic> note) => {
      ...note,
      'status': note['status'] ?? 'todo',
      'priority': note['priority'] ?? 'none',
    };
