// Port of components/general/calendar.vue (used by the due view).
// calendar.vue was a copy of the old date-picker.vue (before its 1.24.6
// redesign) with these differences, which are the flags passed to
// [JalaaliMonthPicker]:
// - header padding space(4) on all sides (date-picker: 16px 28px);
// - prev/next month arrows hidden while the year/month list is open;
// - no "برو به امروز" button;
// - row-gap space() between week rows;
// - `dueDates` get a 4px bullet under the day (success, or error when the
//   day is before today).
//
// Ported quirk: the initial month is `month - 1 || jToday.jm - 1`, so a value
// in Farvardin (month 1 → 0, falsy) opens on today's month. Later value
// changes set the month correctly (the Vue `watch`).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../libs/jalaali.dart' as jalaali;
import '../../router/transitions.dart' show kCssEase;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/jalaali_calculations.dart';
import '../common/base/base_icon.dart';

const Color _kAccent = Color(0xFF00AAFF);
const Color _kTodayBg = Color(0xFFE0F7FA);

const List<String> _dayNames = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
const List<String> _months = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];
const List<int> _jalaaliDays = [6, 0, 1, 2, 3, 4, 5];


class Calendar extends StatelessWidget {
  const Calendar({
    super.key,
    this.value,
    this.onChanged,
    this.dueDates = const [],
  });

  final String? value;
  final ValueChanged<String>? onChanged;
  final List<String> dueDates;

  @override
  Widget build(BuildContext context) => JalaaliMonthPicker(
        value: value ?? getCurrentJalaaliDateTime(),
        onChanged: onChanged,
        showTodayButton: false,
        hideArrowsInYearMonthView: true,
        headerPadding: EdgeInsets.all(space(4)),
        rowGap: space(1),
        dueDates: dueDates,
      );
}

/// The month grid of calendar.vue (it was shared with the old date-picker.vue,
/// which was redesigned upstream; see date_picker.dart).
class JalaaliMonthPicker extends StatefulWidget {
  const JalaaliMonthPicker({
    super.key,
    required this.value,
    this.onChanged,
    this.showTodayButton = true,
    this.hideArrowsInYearMonthView = false,
    this.headerPadding =
        const EdgeInsets.symmetric(vertical: 16, horizontal: 28),
    this.rowGap = 0,
    this.dueDates,
  });

  final String value;
  final ValueChanged<String>? onChanged;
  final bool showTodayButton;
  final bool hideArrowsInYearMonthView;
  final EdgeInsets headerPadding;
  final double rowGap;

  /// calendar.vue `dueDates`: 'jy/jm/jd' strings that get a bullet.
  final List<String>? dueDates;

  @override
  State<JalaaliMonthPicker> createState() => _JalaaliMonthPickerState();
}

class _JalaaliMonthPickerState extends State<JalaaliMonthPicker> {
  late final jalaali.JalaaliDate _jToday = jalaali.toJalaali(DateTime.now());

  late int _year;
  late int _month; // 0-based, like the Vue state
  late int _day;

  bool _showYearMonthPicker = false;
  late List<int> _years;

  final _yearScroll = ScrollController();
  final _monthScroll = ScrollController();

  static const double _listItemHeight = 44; // padding 10 + text line
  static const double _listItemExtent = _listItemHeight + 8; // margin 4px 0
  static const double _listMaxHeight = 270;

  @override
  void initState() {
    super.initState();
    final p = jalaali.splitJalaali(widget.value);
    final year = p[0], month = p[1], day = p[2];
    _year = (year == null || year == 0) ? _jToday.jy : year;
    // JS: `month - 1 || jToday.jm - 1` (0 and NaN are falsy).
    final m0 = month == null ? 0 : month - 1;
    _month = m0 != 0 ? m0 : _jToday.jm - 1;
    _day = (day == null || day == 0) ? _jToday.jd : day;

    // initializeYears: 20 years before and after the state year.
    _years = [for (var y = _year - 20; y <= _year + 20; y++) y];
  }

  @override
  void didUpdateWidget(JalaaliMonthPicker old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      final p = jalaali.splitJalaali(widget.value);
      if (p[0] != null && p[1] != null && p[2] != null) {
        _year = p[0]!;
        _month = p[1]! - 1;
        _day = p[2]!;
      }
    }
  }

  @override
  void dispose() {
    _yearScroll.dispose();
    _monthScroll.dispose();
    super.dispose();
  }

  void _attachPreviousYears() {
    final firstYear = _years.first;
    setState(() {
      _years = [for (var i = 0; i < 10; i++) firstYear - 10 + i, ..._years];
    });
    // The browser keeps scrollTop when content is prepended.
    if (_yearScroll.hasClients) {
      _yearScroll.jumpTo(_yearScroll.offset + 10 * _listItemExtent);
    }
  }

  void _toggleYearMonthPicker() {
    setState(() => _showYearMonthPicker = !_showYearMonthPicker);
    if (!_showYearMonthPicker) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Center the selected year and month inside their lists (smooth).
      void center(ScrollController c, int index) {
        if (!c.hasClients) return;
        final viewport = c.position.viewportDimension;
        final target = index * _listItemExtent -
            (viewport / 2 - _listItemExtent / 2);
        unawaited(c.animateTo(
          target.clamp(0, c.position.maxScrollExtent),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        ));
      }

      // +1 for the leading "..." row.
      center(_yearScroll, _years.indexOf(_year) + 1);
      center(_monthScroll, _month);
    });
  }

  void _prevMonth() => setState(() {
        if (_month == 0) {
          _month = 11;
          _year -= 1;
        } else {
          _month -= 1;
        }
      });

  void _nextMonth() => setState(() {
        if (_month == 11) {
          _month = 0;
          _year += 1;
        } else {
          _month += 1;
        }
      });

  void _moveToToday() {
    setState(() {
      _year = _jToday.jy;
      _month = _jToday.jm - 1;
      _day = _jToday.jd;
    });
    _selectDate(_jToday.jd);
  }

  void _selectDate(int day) {
    setState(() => _day = day);
    widget.onChanged?.call('$_year/${_month + 1}/$_day');
  }

  /// '' (null) for the leading blanks, then 1..monthLength.
  List<int?> _daysInMonth(int year, int month) {
    final length = jalaali.jalaaliMonthLength(year, month + 1);
    final first = jalaali.jsDay(jalaali.jalaaliToDateTime(year, month + 1, 1));
    final offset = _jalaaliDays.indexOf(first);
    return [
      for (var i = 0; i < offset; i++) null,
      for (var i = 1; i <= length; i++) i,
    ];
  }

  bool _isToday(int day) =>
      day == _jToday.jd && _month == _jToday.jm - 1 && _year == _jToday.jy;

  bool _isSelected(int day) {
    final p = jalaali.splitJalaali(widget.value);
    return p[2] == day && p[1] == _month + 1 && p[0] == _year;
  }

  bool _isDateInDues(int day) =>
      widget.dueDates?.contains('$_year/${_month + 1}/$day') ?? false;

  bool _datePassed(int day) {
    final jy = _jToday.jy, jm = _jToday.jm, jd = _jToday.jd;
    return _year < jy ||
        (_year == jy && _month + 1 < jm) ||
        (_year == jy && _month + 1 == jm && day < jd);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textStyle = TextStyle(
      fontFamily: kFontFamily,
      fontSize: 16,
      color: palette.textOnMain10,
    );

    return DefaultTextStyle(
      style: textStyle,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 374),
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            if (!_showYearMonthPicker)
              _monthDays(palette)
            else
              _yearMonthSelector(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final showArrows =
        !(widget.hideArrowsInYearMonthView && _showYearMonthPicker);
    return Padding(
      padding: widget.headerPadding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleYearMonthPicker,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${_months[_month]} $_year'),
                SizedBox(width: space(2)),
                AnimatedRotation(
                  turns: _showYearMonthPicker ? 0.25 : 0,
                  duration: const Duration(milliseconds: 300),
                  curve: kCssEase,
                  child: const BaseIcon('arrow-left',
                      width: 18, height: 18, color: _kAccent),
                ),
              ],
            ),
          ),
          if (showArrows)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _prevMonth,
                  child: Transform.flip(
                    flipX: true,
                    child: const BaseIcon('arrow-left',
                        size: 24, color: _kAccent),
                  ),
                ),
                SizedBox(width: space(10)),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _nextMonth,
                  child:
                      const BaseIcon('arrow-left', size: 24, color: _kAccent),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _monthDays(PoolatoColors palette) {
    final days = _daysInMonth(_year, _month);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              for (final d in _dayNames)
                Expanded(
                  child: Center(
                    child: Text(
                      d,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: palette.textOnMain30,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        LayoutBuilder(builder: (context, constraints) {
          final cellWidth = constraints.maxWidth / 7;
          return Wrap(
            runSpacing: widget.rowGap,
            children: [
              for (final day in days)
                GestureDetector(
                  key: day == null ? null : ValueKey('day-$day'),
                  behavior: HitTestBehavior.opaque,
                  onTap: day == null ? null : () => _selectDate(day),
                  child: SizedBox(
                    width: cellWidth,
                    child: _dayCell(day, palette),
                  ),
                ),
            ],
          );
        }),
        if (widget.showTodayButton)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Padding(
                padding: EdgeInsets.only(top: space(2)),
                child: GestureDetector(
                  onTap: _moveToToday,
                  child: Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
                    decoration: BoxDecoration(
                      color: palette.surfaceContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'برو به امروز',
                      style:
                          TextStyle(fontSize: 12, color: palette.textOnMain10),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _dayCell(int? day, PoolatoColors palette) {
    final selected = day != null && _isSelected(day);
    final today = day != null && _isToday(day);
    Color? bg;
    Color? fg;
    if (today) {
      bg = _kTodayBg;
      fg = _kAccent;
    }
    if (selected) {
      bg = _kAccent;
      fg = Colors.white;
    }
    final showBullet = day != null && _isDateInDues(day);

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Text(
                day?.toString() ?? '',
                style: TextStyle(color: fg ?? palette.textOnMain10),
              ),
            ),
          ),
        ),
        if (showBullet)
          Positioned(
            bottom: 0,
            child: Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: _datePassed(day) ? palette.error : palette.success,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }

  Widget _yearMonthSelector() {
    Widget item(String label, bool selected, VoidCallback onTap, {Key? key}) {
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: _listItemHeight,
          margin: const EdgeInsets.symmetric(vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? _kAccent : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: selected ? const TextStyle(color: Colors.white) : null,
          ),
        ),
      );
    }

    Widget list(ScrollController controller, List<Widget> children) =>
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _listMaxHeight),
            child: ScrollConfiguration(
              behavior: const _NoScrollbar(),
              child: ListView(
                controller: controller,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: children,
              ),
            ),
          ),
        );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        list(_yearScroll, [
          item('...', false, _attachPreviousYears),
          for (final y in _years)
            item('$y', y == _year, () => setState(() => _year = y),
                key: ValueKey('year-$y')),
        ]),
        const SizedBox(width: 20),
        list(_monthScroll, [
          for (var i = 0; i < _months.length; i++)
            item(_months[i], i == _month, () => setState(() => _month = i),
                key: ValueKey('month-$i')),
        ]),
      ],
    );
  }
}

/// `@include hide-scrollbar()`.
class _NoScrollbar extends ScrollBehavior {
  const _NoScrollbar();

  @override
  Widget buildScrollbar(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
