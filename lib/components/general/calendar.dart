// Port of components/general/calendar.vue (used by the due view).
// calendar.vue is a copy of date-picker.vue with these differences, which
// are the flags passed to [JalaaliMonthPicker]:
// - header padding space(4) on all sides (date-picker: 16px 28px);
// - prev/next month arrows hidden while the year/month list is open;
// - no "برو به امروز" button;
// - row-gap space() between week rows;
// - `dueDates` get a 4px bullet under the day (success, or error when the
//   day is before today).
import 'package:flutter/widgets.dart';

import '../../theme/typography.dart';
import '../../utilities/jalaali_calculations.dart';
import 'date_picker.dart';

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
