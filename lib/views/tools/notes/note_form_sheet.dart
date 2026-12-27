// Port of views/tools/notes/note-form-sheet.vue: adds a note or, with
// [existingNote], previews and edits it in the same sheet. The done toggle,
// copy and close on top; the text, the date (a day back / forward), the
// priority and its reminders; saved only by the submit button. Editing also
// offers deleting it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/general/date_picker.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../components/shared/form_fields.dart';
import '../../../components/view_component/reminder/reminders_field.dart';
import '../../../constants/note.dart';
import '../../../plugins/toast/toast.dart';
import '../../../stores/note/note_notifier.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/reminder_utilities.dart';
import 'note_priority_selection.dart';

Future<void> showNoteFormSheet(BuildContext context, {Rec? existingNote}) => showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => NoteFormSheet(existingNote: existingNote),
    );

/// Copies a note's text, with the toast.
void copyNoteText(Object? text) {
  Clipboard.setData(ClipboardData(text: '${text ?? ''}'));
  toast.success('متن یادداشت کپی شد.');
}

/// An item's saved reminders as a form edits them.
List<Rec> formRemindersOf(WidgetRef ref, String type, Object? id) => [
      for (final r in ref.read(reminderProvider).remindersOf(type, id))
        {'id': r['id'], 'offsetDays': r['offsetDays'], 'time': r['time'], 'date': r['date']},
    ];

class NoteFormSheet extends ConsumerStatefulWidget {
  const NoteFormSheet({super.key, this.existingNote});

  /// When given, the sheet edits this note instead of adding one
  final Rec? existingNote;

  @override
  ConsumerState<NoteFormSheet> createState() => _NoteFormSheetState();
}

class _NoteFormSheetState extends ConsumerState<NoteFormSheet> {
  bool get _isEditing => widget.existingNote != null;

  late Rec _note = widget.existingNote != null
      ? {...widget.existingNote!}
      : {
          'text': '',
          'due': getCurrentJalaaliDateTime(),
          'status': NOTE_STATUSES['TODO'],
          'priority': NOTE_PRIORITIES['NONE'],
        };

  // the note's reminders as the form shows them; saved with the note
  late List<Rec> _reminders = _isEditing ? formRemindersOf(ref, 'note', widget.existingNote!['id']) : [];

  late final TextEditingController _text = TextEditingController(text: '${_note['text'] ?? ''}');

  bool _isSaving = false;
  bool _isSaveComplete = false;
  bool _isDeleting = false;
  bool _isDeleteComplete = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(String key, Object? value) => setState(() => _note = {..._note, key: value});

  // only the form's copy changes; saved with the rest
  bool get _isDone => _note['status'] == NOTE_STATUSES['DONE'];

  bool get _canSave => '${_note['text'] ?? ''}'.trim().isNotEmpty;

  Future<void> _openDatePicker() async {
    final picked = await showPoolatoSheet<String>(
      context,
      builder: (sheetContext) => DatePicker(
        value: '${_note['due']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null && mounted) _set('due', picked);
  }

  Future<void> _saveNote() async {
    if (!_canSave || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final store = ref.read(noteProvider.notifier);
    final reminderStore = ref.read(reminderProvider.notifier);
    try {
      var noteId = _note['id'];
      if (_isEditing) {
        await store.editNote(_note);
      } else {
        // a new note's id is made when it's added
        noteId = (await store.createNote(_note))['id'];
      }
      await reminderStore.setTargetReminders({'type': 'note', 'id': noteId}, _reminders);
      if (!mounted) return;
      setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  Future<void> _deleteNote() async {
    setState(() => _isDeleting = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(noteProvider.notifier).deleteNote(_note);
      if (!mounted) return;
      setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _isDeleteComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final keyboard = sheetKeyboardInset(context);
    // opens at 80% of the screen like the reminders sheet, so it doesn't
    // jump between notes; the actions stay at the bottom
    final minHeight = (MediaQuery.sizeOf(context).height - keyboard) * 0.8;

    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.only(bottom: keyboard),
      constraints: BoxConstraints(minHeight: minHeight + keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(p),
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(5)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: space(4),
                      children: [
                        LabeledField(
                          label: 'یادداشت',
                          required: true,
                          child: FormTextArea(
                            key: const ValueKey('note-text'),
                            controller: _text,
                            placeholder: 'مثلا تمدید بیمه ماشین',
                            rows: 3,
                            minHeight: 104,
                            onChanged: (v) => _set('text', v),
                          ),
                        ),
                        LabeledField(
                          label: 'تاریخ',
                          required: true,
                          child: FormDateBox(
                            name: 'note',
                            date: '${_note['due']}',
                            onOpen: _openDatePicker,
                            onChanged: (date) => _set('due', date),
                          ),
                        ),
                        NotePrioritySelection(
                          value: '${_note['priority'] ?? NOTE_PRIORITIES['NONE']}',
                          onChanged: (priority) => _set('priority', priority),
                        ),
                        RemindersField(
                          reminders: _reminders,
                          onChanged: (list) => setState(() => _reminders = list),
                          subtitle: getNoteReminderSubtitle(_note),
                          dueNoun: '',
                          dueDate: '${_note['due']}',
                          allowDate: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(5)),
            child: Row(
              children: [
                Expanded(
                  child: BaseButton(
                    key: const ValueKey('note-submit'),
                    isBlock: true,
                    isLoading: _isSaving,
                    disabled: !_canSave,
                    loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                    prependIcon: _isEditing ? null : 'add',
                    onPressed: _saveNote,
                    child: Text(_isEditing ? 'ذخیره تغییرات' : 'افزودن یادداشت'),
                  ),
                ),
                if (_isEditing) ...[
                  SizedBox(width: space(3)),
                  FormDeleteButton(
                    key: const ValueKey('note-delete'),
                    label: 'حذف یادداشت',
                    color: const Color(0xFF858585),
                    onTap: _deleteNote,
                    isDeleting: _isDeleting,
                    isComplete: _isDeleteComplete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // the done toggle, then copy and close
  Widget _header(PoolatoColors p) {
    const duration = Duration(milliseconds: 200);
    return Padding(
      padding: EdgeInsets.fromLTRB(space(5), space(5), space(5), 0),
      child: Row(
        children: [
          Semantics(
            checked: _isDone,
            child: GestureDetector(
              key: const ValueKey('note-done'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _set('status', _isDone ? NOTE_STATUSES['TODO'] : NOTE_STATUSES['DONE']),
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.ease,
                height: 36,
                padding: EdgeInsetsDirectional.only(start: space(3), end: space(3.5)),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _isDone ? p.primary : p['surface-outline-variant']),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      curve: Curves.ease,
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isDone ? p.primary : p.primary.withValues(alpha: 0),
                        border: Border.all(width: 2, color: _isDone ? p.primary : p.textOnMain30),
                      ),
                      child: _isDone ? BaseIcon('tick', size: 12, color: p.surfaceContainer) : null,
                    ),
                    SizedBox(width: space(2)),
                    Text('انجام شد',
                        style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurface)),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          if (_isEditing) ...[
            SheetRoundButton(
              key: const ValueKey('note-copy'),
              icon: 'copy',
              label: 'کپی متن یادداشت',
              onTap: () => copyNoteText(_note['text']),
            ),
            SizedBox(width: space(2)),
          ],
          SheetRoundButton(
            key: const ValueKey('note-close'),
            icon: 'close',
            label: 'بستن',
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
