// Port of views/due/due-view.vue: everything with a due date, from today on,
// under its day; past days show down to the day picked in the calendar card,
// which scrolls to that day and lights it up. The header has the search and
// each kind of event's page. While the calendar is closed only the list
// scrolls; open, the whole page does.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_expansion.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/general/calendar.dart';
import '../../components/general/search.dart';
import '../../constants/events.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/jalaali_calculations.dart';
import 'due_composable.dart';
import 'due_day_heading.dart';
import 'due_elements.dart';
import 'event.dart';

const Duration _highlight = Duration(milliseconds: 1500);

/// how far the header's background goes on behind the calendar card
const double _overlap = 48;

class DueView extends ConsumerStatefulWidget {
  const DueView({super.key});

  @override
  ConsumerState<DueView> createState() => _DueViewState();
}

class _DueViewState extends ConsumerState<DueView> with SingleTickerProviderStateMixin {
  String _searchQuery = '';
  String _selectedDay = getCurrentJalaaliDateTime();
  bool _isCalendarOpen = false;

  // the page keeps scrolling as a whole until the calendar finished closing
  bool _pageScrolls = false;
  Timer? _closeTimer;

  final ScrollController _pageScroll = ScrollController();
  final ScrollController _listScroll = ScrollController();

  // the header and the calendar keep their state when the layout changes
  final GlobalKey _headerKey = GlobalKey();
  final GlobalKey _calendarKey = GlobalKey();
  final Map<String, GlobalKey> _dayKeys = {};

  // a day's card is rebuilt only when its events change
  final Expando<Widget> _cards = Expando();

  // The day picked in the calendar lights up briefly, to spot it after the
  // scroll: fades in while the scroll runs, holds about a second, fades out
  late final AnimationController _highlightController = AnimationController(vsync: this, duration: _highlight);
  late final Animation<double> _highlightOpacity = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.ease)), weight: 25),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 60),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.ease)), weight: 15),
  ]).animate(_highlightController);
  String? _highlightedDay;

  @override
  void dispose() {
    _closeTimer?.cancel();
    _pageScroll.dispose();
    _listScroll.dispose();
    _highlightController.dispose();
    super.dispose();
  }

  void _toggleCalendar(bool isOpen) {
    _closeTimer?.cancel();
    setState(() {
      _isCalendarOpen = isOpen;
      if (isOpen) _pageScrolls = true;
    });
    if (!isOpen) {
      _closeTimer = Timer(const Duration(milliseconds: 300), () {
        if (mounted) setState(() => _pageScrolls = false);
      });
    }
  }

  void _selectDay(String day) {
    if (day == _selectedDay) return;
    setState(() => _selectedDay = day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToDay(day));
  }

  void _scrollToDay(String day) {
    if (!mounted) return;
    final target = _dayKeys[day]?.currentContext?.findRenderObject();
    if (target == null || !target.attached) return;
    final controller = _pageScrolls ? _pageScroll : _listScroll;
    if (controller.hasClients) {
      final position = controller.position;
      // stop a little below the top edge
      final offset = RenderAbstractViewport.of(target).getOffsetToReveal(target, 0).offset - space(6);
      controller.animateTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    }
    setState(() => _highlightedDay = day);
    _highlightController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groups = searchDueGroups(ref.watch(dueGroupsProvider), _searchQuery);
    final selectedKey = jalaaliDateKey(_selectedDay);
    final shown = [
      for (final group in groups)
        if (isRemainingDue(group) || jalaaliDateKey(group.date) >= selectedKey) group,
    ];
    _dayKeys.removeWhere((date, _) => !shown.any((group) => group.date == date));

    // the floating footer's room
    final bottom = MediaQuery.paddingOf(context).bottom;
    final header = _header(p);
    final calendar = _calendar(p, [for (final group in groups) group.date]);
    final Widget content = shown.isEmpty
        ? _noContent(p)
        : Padding(
            padding: EdgeInsets.fromLTRB(space(6), space(4), space(6), 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: space(2),
              children: [for (final group in shown) _day(p, group)],
            ),
          );
    Widget centered(Widget child) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: kMaxWidth), child: child),
        );

    return ColoredBox(
      color: p.surface,
      child: _pageScrolls
          ? SingleChildScrollView(
              controller: _pageScroll,
              padding: EdgeInsets.only(bottom: bottom),
              child: Column(children: [header, calendar, centered(content)]),
            )
          : Column(
              children: [
                header,
                calendar,
                Expanded(
                  child: shown.isEmpty
                      ? Center(child: SingleChildScrollView(padding: EdgeInsets.only(bottom: bottom), child: content))
                      : centered(SingleChildScrollView(
                          controller: _listScroll,
                          padding: EdgeInsets.only(bottom: bottom),
                          child: content,
                        )),
                ),
              ],
            ),
    );
  }

  Widget _header(PoolatoColors p) => Container(
        key: _headerKey,
        width: double.infinity,
        color: p.primary,
        constraints: const BoxConstraints(minHeight: 160 - _overlap),
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: Padding(
            padding: EdgeInsets.fromLTRB(space(5), space(5), space(5), 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      height: 36,
                      padding: EdgeInsets.symmetric(horizontal: space(3)),
                      decoration: BoxDecoration(
                        color: p.containerBackground.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(space(2)),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text('رویدادها',
                            style: PoolatoTypography.bodySmall
                                .copyWith(fontWeight: FontWeight.w600, color: const Color(0xFFFAFAFA))),
                      ),
                    ),
                    SizedBox(width: space(10)),
                    Expanded(
                      child: Search(value: _searchQuery, onChanged: (query) => setState(() => _searchQuery = query)),
                    ),
                  ],
                ),
                SizedBox(height: space(3)),
                Row(
                  spacing: space(2),
                  children: [
                    for (final event in EVENTS)
                      Expanded(
                        child: Event(
                          key: ValueKey('due-event-${event['key']}'),
                          title: event['title']!,
                          icon: event['icon']!,
                          redirectUrl: event['redirectUrl']!,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _calendar(PoolatoColors p, List<String> dueDates) => Stack(
        key: _calendarKey,
        clipBehavior: Clip.none,
        children: [
          // the header's background; a pixel up, so no seam shows between them
          Positioned(top: -1, left: 0, right: 0, height: _overlap + 1, child: ColoredBox(color: p.primary)),
          Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Padding(
                padding: EdgeInsets.fromLTRB(space(4), space(3), space(4), 0),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: p.surfaceContainer,
                    borderRadius: BorderRadius.circular(space(4)),
                    boxShadow: [BoxShadow(offset: const Offset(0, 2), blurRadius: 4, color: p['background-shadow'])],
                  ),
                  child: BaseExpansion(
                    key: const ValueKey('due-calendar'),
                    expanded: _isCalendarOpen,
                    onChanged: _toggleCalendar,
                    header: DueDayHeading(
                      day: _selectedDay,
                      onChanged: _selectDay,
                      padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
                    ),
                    contentBelow: Calendar(value: _selectedDay, onChanged: _selectDay, dueDates: dueDates),
                  ),
                ),
              ),
            ),
          ),
        ],
      );

  Widget _day(PoolatoColors p, DueGroup group) => RepaintBoundary(
        key: ValueKey('due-group-${group.date}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              key: _dayKeys.putIfAbsent(group.date, GlobalKey.new),
              padding: EdgeInsets.only(top: space(4), bottom: space(2)),
              // the highlight: the row's full width, but only the text's height
              child: AnimatedBuilder(
                animation: _highlightController,
                builder: (context, child) {
                  final opacity = _highlightedDay == group.date ? _highlightOpacity.value : 0.0;
                  return Container(
                    padding: EdgeInsets.symmetric(horizontal: space(6)),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: p.isDark
                          ? Color.fromRGBO(255, 255, 255, 0.08 * opacity)
                          : Color.fromRGBO(43, 49, 50, 0.12 * opacity),
                    ),
                    child: child,
                  );
                },
                child: Text(
                  getDayNameAndDateFromGregorian(group.date),
                  style: TextStyle(
                    fontFamily: kFontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isRemainingDue(group) ? p.textOnMain20 : p.error,
                  ),
                ),
              ),
            ),
            _cards[group] ??= DueElements(
              installments: group.installments,
              notes: group.notes,
              debts: group.debts,
              debtDues: group.debtDues,
              checks: group.checks,
            ),
          ],
        ),
      );

  Widget _noContent(PoolatoColors p) => Padding(
        padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: space(4),
          children: [
            BaseIcon('calendar', size: 48, color: p.border10),
            Text(
              _searchQuery.trim().isNotEmpty ? 'رویدادی با این جستجو پیدا نشد!' : 'هیچ رویدادی برای این روز ندارید!',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain30),
            ),
          ],
        ),
      );
}
