// Port of stores/note/{state,getters,actions}.js (Pinia store `note`). Same
// action names, toasts and thrown errors. Notes are kept when deleted
// (marked isDeleted) so the deletion syncs.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/note.dart';
import '../../index_db/simple_stores.dart';
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/note_schema.dart';
import '../../services/note_service.dart' as note_service;
import '../../services/reminder_scheduler.dart';
import '../../utilities/due_sort_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../reminder/reminder_notifier.dart';
import '../user/user_notifier.dart';

export '../../utilities/rec.dart';

String readStoredNoteSortMode() {
  try {
    final stored = localStorage.getItem(NOTE_SORT_MODE_KEY);
    if (NOTE_SORT_MODES.values.contains(stored)) return stored!;
  } catch (_) {
    // Storage unavailable: the default order
  }
  return NOTE_SORT_MODES['DATE']!;
}

int _byPriority(Rec a, Rec b) => compareNumbers(
      NOTE_PRIORITY_RANK[a['priority']] ?? double.nan,
      NOTE_PRIORITY_RANK[b['priority']] ?? double.nan,
    );

final Map<String, RecCompare> _comparers = {
  'date': compareBy([byDueAsc, byCreationDesc]),
  'priority': compareBy([_byPriority, byDueAsc]),
  'custom': compareBy([byIndexAsc, byCreationDesc]),
};

class NoteState {
  const NoteState({this.notes = const [], this.sortMode = 'date'});

  final List<Rec> notes;

  /// How the notes page orders notes. A per-device preference, not synced
  final String sortMode;

  NoteState copyWith({List<Rec>? notes, String? sortMode}) =>
      NoteState(notes: notes ?? this.notes, sortMode: sortMode ?? this.sortMode);

  /// The latest due date first.
  List<Rec> get sortedNotes => sortAlive(notes, (a, b) => byDueAsc(b, a));

  /// The notes page's order, by the chosen sort mode
  List<Rec> get orderedNotes => sortAlive(notes, _comparers[sortMode] ?? _comparers['date']!);
}

final noteProvider = NotifierProvider<NoteNotifier, NoteState>(NoteNotifier.new);

class NoteNotifier extends Notifier<NoteState> {
  @override
  NoteState build() => NoteState(sortMode: readStoredNoteSortMode());

  /// After every note's index, so the note goes at the end of the custom order
  int nextNoteIndex() => nextIndexOf(state.notes);

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(NOTE_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  // The Vue action returns undefined on an error, which fails the sync's
  // diff: rethrown here, with the same result
  Future<List<Rec>> getServerNotes() async {
    try {
      final res = await note_service.getNotes();
      return [for (final r in res as List) Map<String, dynamic>.from(r as Map)];
    } catch (error) {
      debugPrint('Failed to fetch notes from server: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyNotesIntoServer(List<Rec> notes) async {
    try {
      return await note_service.insertManyNotesIntoServer(notes);
    } catch (error) {
      debugPrint('Failed to send notes to server: $error');
    }
  }

  Future<void> loadNotes() async {
    try {
      final notes = await idbGetNotes();
      state = state.copyWith(notes: [for (final n in notes) withNoteDefaults(n)]);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch notes from indexDB'});
    }
  }

  void _validate(Rec note) {
    try {
      validateNote(note);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }
  }

  Future<Rec> createNote(Rec note) async {
    final notes = await idbGetNotes();

    final isPremium = await isPremiumUser();
    if (!isPremium && notes.where((n) => n['isDeleted'] != true).length >= 2) {
      eventBus.publish(AppEvents.premiumPurchase, 'note');
      throw const PremiumPurchaseError();
    }

    final validNote = <String, dynamic>{
      'priority': NOTE_PRIORITIES['NONE'],
      ...note,
      'status': NOTE_STATUSES['TODO'],
      'id': ObjectId().toHexString(),
      'user': ref.read(userProvider).get<String>('id'),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'index': nextNoteIndex(),
    };
    _validate(validNote);

    await idbStoreNote(validNote);
    state = state.copyWith(notes: [...state.notes, validNote]);
    return validNote;
  }

  Future<void> editNote(Rec note) async {
    final validNote = <String, dynamic>{...note, 'lastModified': DateTime.now().millisecondsSinceEpoch};

    // A note moved to the other tab goes at the end of its custom order
    final savedNote = state.notes.where((n) => n['id'] == note['id']).firstOrNull;
    if (savedNote != null && savedNote['status'] != note['status']) validNote['index'] = nextNoteIndex();
    _validate(validNote);

    await idbUpdateNote(validNote);
    state = state.copyWith(notes: [for (final n in state.notes) n['id'] == validNote['id'] ? validNote : n]);
    // a new due date moves its reminders, a done note has none
    unawaited(rescheduleReminders());
  }

  /// Moves the note to the other tab
  Future<void> toggleNoteStatus(Rec note) => editNote({
        ...note,
        'status': note['status'] == NOTE_STATUSES['DONE'] ? NOTE_STATUSES['TODO'] : NOTE_STATUSES['DONE'],
      });

  Future<void> deleteNote(Rec note) async {
    final noteId = note['id'];
    await idbUpdateNote({...note, 'lastModified': DateTime.now().millisecondsSinceEpoch, 'isDeleted': true});
    state = state.copyWith(notes: [for (final n in state.notes) if (n['id'] != noteId) n]);

    // its reminders go with it; that reschedules too
    await ref.read(reminderProvider.notifier).deleteTargetReminders({'type': 'note', 'id': noteId});
  }
}
