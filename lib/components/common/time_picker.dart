// Port of components/common/time-picker.vue: minute and hour wheels with a
// ':' between them. In RTL the minute column is on the right, so it reads
// "hour : minute" left to right, as in the Vue app.
// v-model `{ hour, minute }` → [value] + [onChanged].
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import 'custom_picker.dart';

typedef TimeOfDayValue = ({int hour, int minute});

final List<PickerItem<int>> _hours = [
  for (var i = 0; i < 24; i++)
    PickerItem(label: i == 0 ? '00' : '$i', value: i),
];
final List<PickerItem<int>> _minutes = [
  for (var i = 0; i < 60; i++)
    PickerItem(label: i == 0 ? '00' : '$i', value: i),
];

class TimePicker extends StatefulWidget {
  const TimePicker({
    super.key,
    this.value = (hour: 0, minute: 0),
    this.onChanged,
    this.height = 150,
    this.width = 50,
    this.showLabels = false,
    this.hourLabel = 'ساعت',
    this.minuteLabel = 'دقیقه',
  });

  final TimeOfDayValue value;
  final ValueChanged<TimeOfDayValue>? onChanged;
  final double height;
  final double width;
  final bool showLabels;
  final String hourLabel;
  final String minuteLabel;

  @override
  State<TimePicker> createState() => _TimePickerState();
}

class _TimePickerState extends State<TimePicker> {
  late PickerItem<int> _selectedHour;
  late PickerItem<int> _selectedMinute;

  PickerItem<int>? _find(List<PickerItem<int>> list, int v) {
    for (final i in list) {
      if (i.value == v) return i;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _selectedHour = _find(_hours, widget.value.hour) ?? _hours.first;
    _selectedMinute = _find(_minutes, widget.value.minute) ?? _minutes.first;
  }

  @override
  void didUpdateWidget(TimePicker old) {
    super.didUpdateWidget(old);
    final h = _find(_hours, widget.value.hour);
    final m = _find(_minutes, widget.value.minute);
    if (h != null && h.value != _selectedHour.value) _selectedHour = h;
    if (m != null && m.value != _selectedMinute.value) _selectedMinute = m;
  }

  void _emit() => widget.onChanged
      ?.call((hour: _selectedHour.value, minute: _selectedMinute.value));

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Row(
        children: [
          Expanded(
            child: CustomPicker<int>(
              items: _minutes,
              label: widget.showLabels ? widget.minuteLabel : '',
              value: _selectedMinute,
              height: widget.height,
              width: widget.width,
              onChanged: (m) {
                _selectedMinute = m;
                _emit();
              },
            ),
          ),
          SizedBox(width: space(2)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(2)),
            child: Text(
              ':',
              style: PoolatoTypography.titleLarge.copyWith(
                fontWeight: FontWeight.bold,
                color: palette.textOnMain10,
              ),
            ),
          ),
          SizedBox(width: space(2)),
          Expanded(
            child: CustomPicker<int>(
              items: _hours,
              label: widget.showLabels ? widget.hourLabel : '',
              value: _selectedHour,
              height: widget.height,
              width: widget.width,
              onChanged: (h) {
                _selectedHour = h;
                _emit();
              },
            ),
          ),
        ],
      ),
    );
  }
}
