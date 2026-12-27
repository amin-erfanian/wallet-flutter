// Port of components/view-component/dashboard/widgets/notes.vue: the first
// [size] notes of the store's date order, done ones too, each with its date;
// a past one in red.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../stores/note/note_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../../utilities/jalaali_calculations.dart';
import 'widget_card.dart';

class NotesWidget extends ConsumerWidget {
  const NotesWidget({super.key, this.size = 3, this.onOpenActions});

  final int size;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final notes = ref.watch(noteProvider).sortedNotes.take(size).toList();
    final todayKey = jalaaliDateKey(getCurrentJalaaliDateTime());
    return WidgetCard(
      widgetKey: 'notes',
      title: 'آخرین یادداشت‌ها',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'notes',
      onOpenActions: onOpenActions,
      child: notes.isEmpty
          ? const WidgetNoContent(icon: 'note', text: 'هیچ یادداشتی ندارید!')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, note) in notes.indexed)
                  _item(p, note, isOverdue: jalaaliDateKey(note['due']) < todayKey, isLast: index == notes.length - 1),
              ],
            ),
    );
  }

  Widget _item(PoolatoColors p, Rec note, {required bool isOverdue, required bool isLast}) => Container(
        key: ValueKey('dashboard-note-${note['id']}'),
        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
        decoration: BoxDecoration(border: isLast ? null : Border(bottom: BorderSide(color: p.border10))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: space(1),
          children: [
            Text(
              '${note['text'] ?? ''}'.replaceAll('\n', ' '),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain10),
            ),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${note['due']}'),
                if (isOverdue) const TextSpan(text: ' (سررسید گذشته)', style: TextStyle(fontSize: 10)),
              ]),
              style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: isOverdue ? p.error : p.textOnMain30),
            ),
          ],
        ),
      );
}
