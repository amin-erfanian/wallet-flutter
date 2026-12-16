// Port of components/general/date-picker.vue (redesigned upstream in 1.24.6).
// v-model (a 'jy/jm/jd' string) → [value] + [onChanged].
//
// Layout: optional title; a navigation row with the month (‹ label ›) and
// the year (‹ label ›), each label opening its sheet (month-bottom-sheet /
// year-bottom-sheet); weekday names; a 7-column grid of 40px round days
// (today outlined, the selected day filled with primary). The grid keeps
// room for six weeks, so the picker keeps its height between months.
// Digits are Persian (`toLocaleString('fa-IR')`).
//
// The old "month - 1 || today" Farvardin quirk is gone upstream: the initial
// month is `(month || jToday.jm) - 1`.
import 'package:flutter/material.dart';

import '../../libs/jalaali.dart' as jalaali;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/persian_digits.dart';
import '../common/base/base_icon.dart';
import '../shared/month_bottom_sheet_component.dart';
import '../shared/year_bottom_sheet_component.dart';

const List<String> _dayNames = ['شنبه', 'یک', 'دو', 'سه', 'چهار', 'پنج', 'جمعه'];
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

// CSS `ease`
const Curve _ease = Cubic(0.25, 0.1, 0.25, 1.0);

class DatePicker extends StatefulWidget {
  const DatePicker({super.key, this.value, this.onChanged, this.title});

  /// 'jy/jm/jd'; null = today (the Vue prop default).
  final String? value;
  final ValueChanged<String>? onChanged;
  final String? title;

  @override
  State<DatePicker> createState() => _DatePickerState();
}

class _DatePickerState extends State<DatePicker> {
  late final jalaali.JalaaliDate _jToday = jalaali.toJalaali(DateTime.now());

  late int _year;
  late int _month; // 0-based, like the Vue state

  String get _value => widget.value ?? getCurrentJalaaliDateTime();

  @override
  void initState() {
    super.initState();
    final p = jalaali.splitJalaali(_value);
    final year = p[0], month = p[1];
    // JS `year || jToday.jy`, `(month || jToday.jm) - 1` (0 and NaN are falsy)
    _year = (year == null || year == 0) ? _jToday.jy : year;
    _month = ((month == null || month == 0) ? _jToday.jm : month) - 1;
  }

  @override
  void didUpdateWidget(DatePicker old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      final p = jalaali.splitJalaali(_value);
      if (p[0] != null && p[1] != null) {
        _year = p[0]!;
        _month = p[1]! - 1;
      }
    }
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

  Future<void> _openMonthSheet() async {
    final month = await showMonthBottomSheet(context, months: _months, selectedMonth: _month);
    if (month != null && mounted) setState(() => _month = month);
  }

  Future<void> _openYearSheet() async {
    final year = await showYearBottomSheet(context, selectedYear: _year, currentYear: _jToday.jy);
    if (year != null && mounted) setState(() => _year = year);
  }

  /// null for the leading blanks, then 1..monthLength.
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
    final p = jalaali.splitJalaali(_value);
    return p[2] == day && p[1] == _month + 1 && p[0] == _year;
  }

  void _selectDate(int day) => widget.onChanged?.call('$_year/${_month + 1}/$day');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.title != null) ...[
            Text(
              widget.title!,
              style: PoolatoTypography.vTitleMedium.copyWith(
                letterSpacing: -0.004 * 16,
                color: p.onSurface,
              ),
            ),
            SizedBox(height: space(6)),
          ],
          _navigation(p),
          SizedBox(height: space(1)),
          _weekdays(p),
          SizedBox(height: space(2)),
          _days(p),
        ],
      ),
    );
  }

  // the negative margin offsets the chevrons' tap padding, keeping the outer
  // chevrons aligned with the content edge
  Widget _navigation(PoolatoColors p) {
    return SizedBox(
      height: 48,
      child: LayoutBuilder(
        builder: (context, constraints) => OverflowBox(
          // margin: 0 calc(-1 * space(3))
          minWidth: constraints.maxWidth + 2 * space(3),
          maxWidth: constraints.maxWidth + 2 * space(3),
          child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _period(
                    p,
                    label: _months[_month],
                    labelWidth: 72,
                    labelKey: const ValueKey('month-label'),
                    prevLabel: 'ماه قبل',
                    nextLabel: 'ماه بعد',
                    onPrev: _prevMonth,
                    onNext: _nextMonth,
                    onLabel: _openMonthSheet,
                  ),
                  _period(
                    p,
                    label: toPersianDigits(_year),
                    labelWidth: 44,
                    labelKey: const ValueKey('year-label'),
                    prevLabel: 'سال قبل',
                    nextLabel: 'سال بعد',
                    onPrev: () => setState(() => _year -= 1),
                    onNext: () => setState(() => _year += 1),
                    onLabel: _openYearSheet,
                  ),
                ],
          ),
        ),
      ),
    );
  }

  Widget _period(
    PoolatoColors p, {
    required String label,
    required double labelWidth,
    required Key labelKey,
    required String prevLabel,
    required String nextLabel,
    required VoidCallback onPrev,
    required VoidCallback onNext,
    required VoidCallback onLabel,
  }) {
    Widget step(String semantics, VoidCallback onTap, {required bool isPrev}) {
      // in rtl the previous period is on the right
      Widget icon = BaseIcon('chevron-left', size: 20, color: p.onSurfaceVariant);
      if (isPrev) icon = Transform.flip(flipX: true, child: icon);
      return Semantics(
        button: true,
        label: semantics,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space(3)),
            child: Center(child: icon),
          ),
        ),
      );
    }

    return SizedBox(
      height: 36,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(prevLabel, onPrev, isPrev: true),
          GestureDetector(
            key: labelKey,
            behavior: HitTestBehavior.opaque,
            onTap: onLabel,
            child: SizedBox(
              // fixed widths, wider than the longest month (اردیبهشت) and a
              // four-digit year, keep the chevrons in place as the label changes
              width: labelWidth,
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: PoolatoTypography.vBodyMedium.copyWith(color: p.onSurfaceVariant),
                ),
              ),
            ),
          ),
          step(nextLabel, onNext, isPrev: false),
        ],
      ),
    );
  }

  Widget _weekdays(PoolatoColors p) {
    return Row(
      children: [
        for (var i = 0; i < _dayNames.length; i++) ...[
          if (i > 0) SizedBox(width: space(1)),
          Expanded(
            child: SizedBox(
              height: 32,
              child: Center(
                child: Text(
                  _dayNames[i],
                  maxLines: 1,
                  softWrap: false,
                  style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _days(PoolatoColors p) {
    final days = _daysInMonth(_year, _month);
    final rows = <List<int?>>[
      for (var i = 0; i < days.length; i += 7)
        [for (var j = i; j < i + 7; j++) j < days.length ? days[j] : null],
    ];
    return ConstrainedBox(
      // room for six weeks, so the sheet keeps its height between months
      constraints: const BoxConstraints(minHeight: 260),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) SizedBox(height: space(1)),
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  for (var c = 0; c < 7; c++) ...[
                    if (c > 0) SizedBox(width: space(1)),
                    Expanded(
                      child: rows[r][c] == null ? const SizedBox() : Center(child: _day(p, rows[r][c]!)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _day(PoolatoColors p, int day) {
    final isSelected = _isSelected(day);
    final isToday = _isToday(day);
    return GestureDetector(
      key: ValueKey('day-$day'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _selectDate(day),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: _ease,
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? p.primary : const Color(0x00000000),
          border: Border.all(
            color: (isSelected || isToday) ? p.primary : const Color(0x00000000),
          ),
          shape: BoxShape.circle,
        ),
        child: Text(
          toPersianDigits(day),
          style: PoolatoTypography.vBodyMedium.copyWith(
            color: isSelected ? const Color(0xFFFFFFFF) : p.onSurface,
          ),
        ),
      ),
    );
  }
}
