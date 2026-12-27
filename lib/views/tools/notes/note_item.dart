// Port of views/tools/notes/note-item.vue: the notes page's card. The drag
// handle, the done checkbox and the text (two lines); then the date, the
// priority and how many reminders it has. (The Vue file's compact `hasIcon`
// card isn't used any more: the due page draws its notes itself.)
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/general/flip_reorder.dart';
import '../../../constants/note.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/jalaali_calculations.dart';

class NoteItem extends ConsumerStatefulWidget {
  const NoteItem({
    super.key,
    required this.note,
    required this.onEdit,
    required this.onToggle,
    this.showDragHandle = false,
    this.dragHandle,
  });

  final Rec note;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final bool showDragHandle;
  final Widget Function(Widget handle)? dragHandle;

  @override
  ConsumerState<NoteItem> createState() => _NoteItemState();
}

class _NoteItemState extends ConsumerState<NoteItem> {
  // The checkbox shows the new state as soon as it's tapped, while the page
  // plays the note out of its tab; the saved status takes over after
  bool? _pendingDone;

  bool _isDoneIn(Rec note) => note['status'] == NOTE_STATUSES['DONE'];

  @override
  void didUpdateWidget(NoteItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isDoneIn(oldWidget.note) != _isDoneIn(widget.note)) _pendingDone = null;
  }

  void _toggle() {
    if (_pendingDone != null) return;
    setState(() => _pendingDone = !_isDoneIn(widget.note));
    widget.onToggle();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final note = widget.note;
    final isDone = _isDoneIn(note);
    final shownDone = _pendingDone ?? isDone;
    final priority = '${note['priority'] ?? NOTE_PRIORITIES['NONE']}';
    final priorityColor = p.notePriority(priority);
    // a done note has nothing left to remind of
    final reminderCount =
        isDone ? 0 : ref.watch(reminderProvider.select((s) => s.remindersOf('note', note['id']).length));
    // Done notes aren't overdue, same as the date headers on the notes page
    final isOverdue =
        !isDone && jalaaliDateKey(note['due']) < jalaaliDateKey(getCurrentJalaaliDateTime());

    final small = PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30);
    Widget metaItem(String icon, String text, {bool overdue = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BaseIcon(icon, size: 14, color: overdue ? p.error : p.textOnMain30),
            SizedBox(width: space(1)),
            Text(text, style: overdue ? small.copyWith(color: p.error, fontWeight: FontWeight.w500) : small),
          ],
        );

    return GestureDetector(
      key: ValueKey('note-${note['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.onEdit,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: 14),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r4x)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // the drag handle shows up in this line only: the meta row below
            // stays where it is
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // level with the checkbox
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: CardDragHandle(shown: widget.showDragHandle, wrap: widget.dragHandle),
                ),
                Semantics(
                  button: true,
                  label: shownDone ? 'علامت انجام نشده' : 'علامت انجام شده',
                  child: GestureDetector(
                    key: ValueKey('note-check-${note['id']}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggle,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.ease,
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(top: 2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: shownDone ? p.primary : p.primary.withValues(alpha: 0),
                        border: Border.all(width: 2, color: shownDone ? p.primary : p.textOnMain30),
                      ),
                      child: shownDone ? BaseIcon('tick', size: 14, color: p.surfaceContainer) : null,
                    ),
                  ),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: Text(
                    '${note['text'] ?? ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: PoolatoTypography.bodyMedium.copyWith(
                      color: shownDone ? p.textOnMain30 : p.textOnMain10,
                      decoration: shownDone ? TextDecoration.lineThrough : null,
                      decorationColor: p.textOnMain30,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: space(1)),
            // under the title: past the checkbox (24px) and the line's gap
            Padding(
              padding: EdgeInsetsDirectional.only(start: 24 + space(3)),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  metaItem('calendar.outline', formatRelativeJalaaliDate('${note['due'] ?? ''}'), overdue: isOverdue),
                  if (priority != NOTE_PRIORITIES['NONE'])
                    Container(
                      padding: EdgeInsets.symmetric(vertical: 1, horizontal: space(2)),
                      decoration: BoxDecoration(
                        color: priorityColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(Radii.r2x),
                      ),
                      child: Text(
                        'اولویت ${NOTE_PRIORITY_MAPPER[priority] ?? ''}',
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: priorityColor),
                      ),
                    ),
                  if (reminderCount > 0) metaItem('notification.outline', '$reminderCount یادآور'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
