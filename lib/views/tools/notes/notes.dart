// Port of views/tools/notes/notes.vue: the to-do and done tabs, each in the
// chosen order: by date (under past, today and upcoming), by priority, or
// custom (dragged by the handle). Changing the order slides the notes to
// their new places (FLIP). A ticked note leaves toward the other tab while
// its space closes. Tapping a note opens it in the form sheet.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/general/flip_reorder.dart';
import '../../../components/general/options.dart';
import '../../../components/shared/form_fields.dart';
import '../../../constants/note.dart';
import '../../../stores/note/note_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/jalaali_calculations.dart';
import 'note_form_sheet.dart';
import 'note_item.dart';

const List<String> _statusTabs = ['todo', 'done'];
const Duration _tabDuration = Duration(milliseconds: 200);
const Duration _checkShown = Duration(milliseconds: 250);
const Duration _leave = Duration(milliseconds: 300);

class NotesView extends ConsumerStatefulWidget {
  const NotesView({super.key});

  @override
  ConsumerState<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends ConsumerState<NotesView> with TickerProviderStateMixin, FlipReorder {
  String _activeStatus = 'todo';

  // The notes slide toward the side of the opened tab: out, then in
  // (mode="out-in"), so only one tab is ever built
  String _shownStatus = 'todo';
  bool _isForward = true;
  late final AnimationController _tab = AnimationController(vsync: this, duration: _tabDuration, value: 1);

  // moving to the other tab: the ids on their way, and the ones sliding out
  final Set<Object?> _togglingIds = {};
  final Set<Object?> _leavingIds = {};

  // the dragged order, shown until the store has the new indexes
  List<Rec>? _dragged;

  @override
  void initState() {
    super.initState();
    showDragHandle = ref.read(noteProvider).sortMode == NOTE_SORT_MODES['CUSTOM'];
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _switchTab(String status) async {
    if (status == _activeStatus) return;
    setState(() {
      _isForward = _statusTabs.indexOf(status) > _statusTabs.indexOf(_activeStatus);
      _activeStatus = status;
      _dragged = null;
    });
    // already on its way out: it opens whichever tab is active by then
    if (_tab.status == AnimationStatus.reverse) return;
    await _tab.reverse().orCancel.catchError((_) {});
    if (!mounted) return;
    setState(() => _shownStatus = _activeStatus);
    _tab.forward();
  }

  void _handleMenuAction(String key) {
    if (!NOTE_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(noteProvider).sortMode) return;
    animateReorder(() => ref.read(noteProvider.notifier).setSortMode(key));
    showDragHandleLater(key == NOTE_SORT_MODES['CUSTOM']);
  }

  // Saves the dragged order as the notes' indexes (synced to the server)
  Future<void> _updateOrder(List<Rec> list, int oldIndex, int newIndex) async {
    final reordered = [...list];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    setState(() => _dragged = reordered);
    final store = ref.read(noteProvider.notifier);
    await Future.wait([
      for (final (index, note) in reordered.indexed)
        if (note['index'] != index)
          store.editNote({...note, 'index': index}).catchError((Object error) => debugPrint('$error')),
    ]);
    if (mounted) setState(() => _dragged = null);
  }

  // The checkbox fills first, then the note slides toward the tab it goes to
  // while its space closes, and what's left settles into place
  Future<void> _handleToggleStatus(Rec note) async {
    final id = note['id'];
    if (!_togglingIds.add(id)) return;
    final store = ref.read(noteProvider.notifier);
    try {
      await Future<void>.delayed(_checkShown);
      if (mounted) {
        setState(() => _leavingIds.add(id));
        await Future<void>.delayed(_leave);
      }
      // a date group left empty goes too: the rest slide into place
      if (mounted) {
        await animateReorder(() => store.toggleNoteStatus(note));
      } else {
        await store.toggleNoteStatus(note);
      }
    } catch (error) {
      // not saved: it stays where it was
      debugPrint('$error');
    } finally {
      _togglingIds.remove(id);
      if (mounted) setState(() => _leavingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(noteProvider);
    final notes = state.orderedNotes;
    int count(String status) => notes.where((n) => n['status'] == status).length;
    String? sortIcon(String mode) => state.sortMode == mode ? 'tick' : null;

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'یادداشت‌ها',
            returnPath: '/tools',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BaseHeaderButton(
                  key: const ValueKey('notes-header-add'),
                  icon: 'add',
                  label: 'افزودن یادداشت',
                  onPressed: () => showNoteFormSheet(context),
                ),
                SizedBox(width: space(3)),
                Options(
                  size: 40,
                  iconSize: 20,
                  triggerColor: p.surfaceContainer,
                  iconColor: p.onSurface,
                  options: [
                    OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
                      OptionItem(key: 'date', text: 'بر اساس تاریخ', icon: sortIcon('date')),
                      OptionItem(key: 'priority', text: 'بر اساس اولویت', icon: sortIcon('priority')),
                      OptionItem(key: 'custom', text: 'دستی', icon: sortIcon('custom')),
                    ]),
                  ],
                  onOptionClick: _handleMenuAction,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.all(space(4)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BaseTabSwitcher(
                          // the default is lighter than this page's background
                          backgroundColor: p.onSurfaceVariant.withValues(alpha: 0.12),
                          value: _activeStatus,
                          tabs: [
                            for (final status in _statusTabs)
                              (key: status, label: '${NOTE_STATUS_MAPPER[status]} (${count(status)})'),
                          ],
                          onChanged: _switchTab,
                        ),
                        SizedBox(height: space(3)),
                        AnimatedBuilder(
                          animation: _tab,
                          builder: (context, child) {
                            final t = Curves.ease.transform(_tab.value);
                            // In RTL the next tab is on the left, so its notes
                            // come in from the left
                            final isLeaving = _tab.status == AnimationStatus.reverse;
                            final side = isLeaving == _isForward ? 24.0 : -24.0;
                            return Opacity(
                              opacity: t,
                              child: Transform.translate(offset: Offset(side * (1 - t), 0), child: child),
                            );
                          },
                          child: _notes(p, state.sortMode, [
                            for (final n in notes)
                              if (n['status'] == _shownStatus) n,
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Every card carries the space(3) gap under it, so a leaving one takes its
  // gap with it
  Widget _notes(PoolatoColors p, String sortMode, List<Rec> notes) {
    final List<Widget> list;
    if (sortMode == NOTE_SORT_MODES['DATE']) {
      list = _byDate(p, notes);
    } else if (sortMode == NOTE_SORT_MODES['CUSTOM']) {
      final shown = _dragged ?? notes;
      list = [
        reorderableCards(
          itemCount: shown.length,
          keyOf: (index) => ValueKey(shown[index]['id']),
          onReorder: (oldIndex, newIndex) => _updateOrder(shown, oldIndex, newIndex),
          itemBuilder: (index, dragHandle) => _card(shown[index], dragHandle),
        ),
      ];
    } else {
      list = [for (final note in notes) _card(note)];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...list,
        SizedBox(height: space(1)),
        flipCard(
          'add-card',
          AddCard(
            key: const ValueKey('notes-add-card'),
            text: 'افزودن یادداشت جدید',
            color: p.textOnMain10,
            onTap: () => showNoteFormSheet(context),
          ),
        ),
      ],
    );
  }

  // by date: past, today and upcoming, each note showing its own date. The
  // notes are already ordered by date in this mode
  List<Widget> _byDate(PoolatoColors p, List<Rec> notes) {
    final today = getCurrentJalaaliDateTime();
    final todayKey = jalaaliDateKey(today);
    final widgets = <Widget>[];
    int? lastSide;
    for (final note in notes) {
      final side = jalaaliDateKey(note['due']).compareTo(todayKey);
      if (side != lastSide) {
        lastSide = side;
        final isPast = side < 0;
        widgets.add(Padding(
          key: ValueKey('notes-group-$side'),
          padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), space(3)),
          child: Text(
            isPast
                ? 'گذشته'
                : side == 0
                    ? 'امروز · ${formatJalaaliFullDate(today, showYear: false)}'
                    : 'آینده',
            style: TextStyle(
              fontFamily: kFontFamily,
              fontSize: 13,
              height: 20 / 13,
              fontWeight: FontWeight.w700,
              color: isPast && _shownStatus == NOTE_STATUSES['TODO'] ? p.error : p.textOnMain10,
            ),
          ),
        ));
      }
      widgets.add(_card(note));
    }
    return widgets;
  }

  Widget _card(Rec note, [Widget Function(Widget)? dragHandle]) {
    final id = note['id'];
    return _LeavingCard(
      key: ValueKey('note-slot-$id'),
      leaving: _leavingIds.contains(id),
      // RTL: the done tab is on the left, the to-do one on the right
      shift: note['status'] == NOTE_STATUSES['DONE'] ? 32 : -32,
      child: Padding(
        padding: EdgeInsets.only(bottom: space(3)),
        child: flipCard(
          id,
          NoteItem(
            note: note,
            showDragHandle: showDragHandle,
            dragHandle: dragHandle,
            onEdit: () => showNoteFormSheet(context, existingNote: {...note}),
            onToggle: () => _handleToggleStatus(note),
          ),
        ),
      ),
    );
  }
}

/// animateLeave: the card's space closes over 300ms while it fades (210ms)
/// and slides [shift] px.
class _LeavingCard extends StatelessWidget {
  const _LeavingCard({super.key, required this.leaving, required this.shift, required this.child});

  final bool leaving;
  final double shift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: leaving ? 1 : 0),
      duration: leaving ? _leave : Duration.zero,
      builder: (context, t, child) {
        final closed = Curves.ease.transform(t);
        final faded = Curves.ease.transform(math.min(1, t / 0.7));
        return ClipRect(
          // nothing to clip until it leaves (a sliding card passes its slot)
          clipper: t == 0 ? const _NoClip() : null,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - closed,
            child: Opacity(
              opacity: 1 - faded,
              child: Transform.translate(offset: Offset(shift * closed, 0), child: child),
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _NoClip extends CustomClipper<Rect> {
  const _NoClip();

  @override
  Rect getClip(Size size) => const Rect.fromLTRB(-10000, -10000, 10000, 10000);

  @override
  bool shouldReclip(_NoClip oldClipper) => false;
}
