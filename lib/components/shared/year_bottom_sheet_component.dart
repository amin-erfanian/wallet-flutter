// Port of components/shared/year-bottom-sheet.component.vue.
// The years from FIRST_YEAR (1300) to YEARS_AHEAD (10) after the current one,
// newest first, in a 3-column grid that scrolls inside 50% of the screen
// height and opens centred on the selected year. Picking one closes the
// sheet with it (the Vue `select:year` event).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/persian_digits.dart';
import '../common/base/base_bottom_sheet.dart';
import 'month_bottom_sheet_component.dart' show PeriodSheetBody, PeriodSheetItem;

const int _firstYear = 1300;
const int _yearsAhead = 10;

/// Opens the sheet; completes with the picked year, or null.
Future<int?> showYearBottomSheet(
  BuildContext context, {
  int? selectedYear,
  required int currentYear,
}) {
  return showPoolatoSheet<int>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => YearBottomSheet(selectedYear: selectedYear, currentYear: currentYear),
  );
}

class YearBottomSheet extends StatefulWidget {
  const YearBottomSheet({super.key, this.selectedYear, required this.currentYear});

  final int? selectedYear;

  /// The current jalaali year; the list ends [_yearsAhead] after it.
  final int currentYear;

  @override
  State<YearBottomSheet> createState() => _YearBottomSheetState();
}

class _YearBottomSheetState extends State<YearBottomSheet> {
  final _list = ScrollController();

  // newest first; widened when the calendar was navigated out of range
  late final List<int> _years = () {
    final selected = widget.selectedYear;
    final first = math.min(_firstYear, selected ?? _firstYear);
    final last = math.max(widget.currentYear + _yearsAhead, selected ?? 0);
    return [for (var y = last; y >= first; y--) y];
  }();

  @override
  void initState() {
    super.initState();
    // the list scrolls on its own: centre the selected year in it
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = _years.indexOf(widget.selectedYear ?? -1);
      if (index < 0 || !_list.hasClients) return;
      final position = _list.position;
      final rowExtent = 48 + space(3);
      final row = index ~/ 3;
      final target = row * rowExtent - position.viewportDimension / 2 + 48 / 2;
      _list.jumpTo(target.clamp(0, position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PeriodSheetBody(
      title: 'انتخاب سال',
      listController: _list,
      // max-height: 50dvh
      listMaxHeight: MediaQuery.sizeOf(context).height * 0.5,
      children: [
        for (final year in _years)
          PeriodSheetItem(
            key: ValueKey('year-$year'),
            label: toPersianDigits(year),
            isSelected: year == widget.selectedYear,
            onTap: () => Navigator.of(context).pop(year),
          ),
      ],
    );
  }
}
