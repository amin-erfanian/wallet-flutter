// Port of components/view-component/reminder/reminders-sheet.vue: adds or
// edits one reminder of a list. "چه روزی؟" chips (days before the due
// date) or سفارشی (any number of days, or, with [allowDate], a day of its
// own), the time (5-minute steps), and a sentence saying when it fires; a
// reminder at the same day and time as another is refused. Every change of
// the list is handed back at once ([onChanged]). The first reminder saved
// asks for the notification permission, after a page explaining why.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../constants/reminder.dart';
import '../../../libs/object_id.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/reminder_utilities.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_icon.dart';
import '../../common/base/base_tab_switcher.dart';
import '../../common/time_picker.dart';
import '../../general/date_picker.dart';

/// The step the sheet opens on: add, or edit the reminder with [id].
typedef ReminderSheetStart = ({String step, Object? id});

const List<TabItem> _customModeTabs = [
  (key: 'days', label: 'چند روز قبل'),
  (key: 'date', label: 'انتخاب تاریخ'),
];

String _shiftJalaali(String date, int days) {
  final p = date.split('/').map((s) => int.tryParse(s) ?? 0).toList();
  final next = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
  return '${next.jy}/${next.jm}/${next.jd}';
}

/// Opens the sheet on [start]; past the limit an add doesn't open it.
Future<void> showRemindersSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> reminders,
  required ValueChanged<List<Map<String, dynamic>>> onChanged,
  ReminderSheetStart start = (step: 'add', id: null),
  String subtitle = '',
  String dueNoun = 'سررسید',
  String dueDate = '',
  bool allowDate = false,
  bool daily = false,
  int? max,
}) async {
  final toEdit = start.step == 'edit' ? reminders.where((r) => r['id'] == start.id).firstOrNull : null;
  // the page offers no add past the limit, so this isn't reached
  if (toEdit == null && !canAddReminder(reminders, isDaily: daily, max: max)) return;
  await showPoolatoSheet<void>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => RemindersSheet(
      reminders: reminders,
      onChanged: onChanged,
      toEdit: toEdit,
      subtitle: subtitle,
      dueNoun: dueNoun,
      dueDate: dueDate,
      allowDate: allowDate,
      daily: daily,
    ),
  );
}

class RemindersSheet extends ConsumerStatefulWidget {
  const RemindersSheet({
    super.key,
    required this.reminders,
    required this.onChanged,
    this.toEdit,
    this.subtitle = '',
    this.dueNoun = 'سررسید',
    this.dueDate = '',
    this.allowDate = false,
    this.daily = false,
  });

  /// { id, offsetDays, time, date } each
  final List<Map<String, dynamic>> reminders;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;
  final Map<String, dynamic>? toEdit;

  /// "ماشین · موعد هر قسط، روز 10 ماه", under the form's title
  final String subtitle;

  /// "هر قسط" in "1 روز قبل از هر قسط، ساعت 21:00"
  final String dueNoun;

  /// a one-time item's due date (Jalaali); none for a loan
  final String dueDate;

  /// سفارشی can also pick a day of its own instead of days before
  final bool allowDate;

  /// a reminder of every day, with only a time to pick
  final bool daily;

  @override
  ConsumerState<RemindersSheet> createState() => _RemindersSheetState();
}

class _RemindersSheetState extends ConsumerState<RemindersSheet> {
  String _step = 'form';
  late List<Map<String, dynamic>> _reminders = [...widget.reminders];
  late Map<String, dynamic> _draft;
  late bool _isEditing;
  late bool _isCustom;

  @override
  void initState() {
    super.initState();
    final toEdit = widget.toEdit;
    if (toEdit != null) {
      _draft = {
        'id': toEdit['id'],
        'offsetDays': toEdit['offsetDays'],
        'time': toEdit['time'],
        'date': jsTruthy(toEdit['date']) ? toEdit['date'] : null,
      };
      _isEditing = true;
      _isCustom = jsTruthy(toEdit['date']) || !REMINDER_PRESET_OFFSETS.contains(toEdit['offsetDays']);
    } else {
      _draft = {
        'id': ObjectId().toHexString(),
        ...DEFAULT_REMINDER,
        if (widget.daily) ...{'offsetDays': 0, 'time': getFreeDailyTime(_reminders)},
        'date': null,
      };
      _isEditing = false;
      _isCustom = !REMINDER_PRESET_OFFSETS.contains(_draft['offsetDays']);
    }
  }

  int get _offset => (jsNumber(_draft['offsetDays'])).toInt();

  // سفارشی: days before the due date, or a date of its own
  bool get _isDateMode => jsTruthy(_draft['date']);

  void _setCustomMode(String mode) => setState(() {
        if (mode == 'days') {
          _draft['date'] = null;
          return;
        }
        // starts on the day the days-before one would fire
        final due = widget.dueDate.isNotEmpty ? widget.dueDate : getCurrentJalaaliDateTime();
        _draft['date'] = _shiftJalaali(due, -_offset);
      });

  bool get _isDuplicate => hasDuplicateReminder(_reminders, _draft);

  void _selectPreset(int offset) => setState(() {
        _isCustom = false;
        _draft['offsetDays'] = offset;
        _draft['date'] = null;
      });

  // starts from 2 days, the first one no chip offers
  void _selectCustom() => setState(() {
        if (!_isCustom && REMINDER_PRESET_OFFSETS.contains(_draft['offsetDays'])) _draft['offsetDays'] = 2;
        _isCustom = true;
      });

  void _stepOffset(int delta) => setState(() {
        _draft['offsetDays'] = (_offset + delta).clamp(0, MAX_REMINDER_OFFSET);
      });

  bool get _needsPermission => !['granted', 'denied', 'unsupported'].contains(ref.read(reminderProvider).permission);

  void _emit(List<Map<String, dynamic>> list) {
    _reminders = list;
    widget.onChanged(list);
  }

  void _saveDraft() {
    if (_isDuplicate) return;
    final saved = {..._draft};
    _emit([for (final r in _reminders) if (r['id'] != saved['id']) r, saved]);

    // the first reminder is when the app asks to send notifications;
    // otherwise it's done: the page or form lists the reminders
    if (_needsPermission) {
      setState(() => _step = 'permission');
    } else {
      _close();
    }
  }

  void _removeDraft() {
    _emit([for (final r in _reminders) if (r['id'] != _draft['id']) r]);
    _close();
  }

  Future<void> _allowNotifications() async {
    await ref.read(reminderProvider.notifier).requestPermission();
    _close();
  }

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openDatePicker() async {
    final picked = await showPoolatoSheet<String>(
      context,
      builder: (sheetContext) => DatePicker(
        value: '${_draft['date']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null && mounted) setState(() => _draft['date'] = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    ref.watch(reminderProvider.select((s) => s.permission));
    // opens at 80% of the screen and grows with longer content
    // (a daily one only has a time to pick)
    final minHeight = widget.daily ? 0.0 : MediaQuery.sizeOf(context).height * 0.8;
    final content = _step == 'form' ? _form(p) : _permission(p);
    return Container(
      color: p.surfaceContainer,
      constraints: BoxConstraints(minHeight: minHeight),
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(6)),
      child: content,
    );
  }

  Widget _label(PoolatoColors p, String text) => Padding(
        padding: EdgeInsets.symmetric(horizontal: space(1)),
        child: Text(text, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
      );

  Widget _form(PoolatoColors p) {
    final time = parseTime(_draft['time']);
    final small = PoolatoTypography.bodySmall;

    Widget chip(String label, bool checked, VoidCallback onTap, Key key) => Semantics(
          inMutuallyExclusiveGroup: true,
          checked: checked,
          child: GestureDetector(
            key: key,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 40,
              padding: EdgeInsets.symmetric(horizontal: space(3)),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: checked ? p['primary-container'] : p.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(Radii.r3x),
                border: Border.all(color: checked ? p.primary : p.surfaceContainerHigh),
              ),
              child: Text(label,
                  style: small.copyWith(
                    fontWeight: checked ? FontWeight.w700 : FontWeight.w500,
                    color: checked ? p.primary : p.onSurfaceVariant,
                  )),
            ),
          ),
        );

    Widget stepper() => Container(
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.r3x),
            border: Border.all(color: p['surface-outline-variant']),
          ),
          child: Row(
            children: [
              _stepButton(p, '+', 'اضافه کردن', _offset < MAX_REMINDER_OFFSET, () => _stepOffset(1)),
              Expanded(
                child: Center(
                  child: Text(getOffsetLabel(_offset),
                      style: PoolatoTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                ),
              ),
              _stepButton(p, '−', 'کم کردن', _offset > 0, () => _stepOffset(-1)),
            ],
          ),
        );

    Widget dateField() => Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.r3x),
            border: Border.all(color: p['surface-outline-variant']),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  key: const ValueKey('reminder-date'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _openDatePicker,
                  child: Row(
                    children: [
                      BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                      SizedBox(width: space(2)),
                      Flexible(
                        child: Text(formatJalaaliFullDate('${_draft['date']}'),
                            style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text'])),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: space(1)),
              // RTL: right goes back a day, left goes forward
              _dayStep(p, -1),
              SizedBox(width: space(1)),
              _dayStep(p, 1),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Semantics(
              button: true,
              label: 'بستن',
              child: GestureDetector(
                onTap: _close,
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface),
                  child: BaseIcon('back', size: 22, color: p.onSurface),
                ),
              ),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: space(1)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_isEditing ? 'ویرایش یادآور' : 'افزودن یادآور',
                        style: PoolatoTypography.titleSmall.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                    if (widget.subtitle.isNotEmpty)
                      Text(widget.subtitle, style: small.copyWith(color: p.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (!widget.daily) ...[
          SizedBox(height: space(4)),
          _label(p, 'چه روزی؟'),
          SizedBox(height: space(1.5)),
          Wrap(
            spacing: space(2),
            runSpacing: space(2),
            children: [
              for (final offset in REMINDER_PRESET_OFFSETS)
                chip(getOffsetLabel(offset), !_isCustom && _draft['offsetDays'] == offset, () => _selectPreset(offset),
                    ValueKey('reminder-chip-$offset')),
              chip('سفارشی', _isCustom, _selectCustom, const ValueKey('reminder-chip-custom')),
            ],
          ),
        ],
        if (_isCustom && widget.allowDate) ...[
          SizedBox(height: space(4)),
          BaseTabSwitcher(tabs: _customModeTabs, value: _isDateMode ? 'date' : 'days', onChanged: _setCustomMode),
        ],
        if (_isCustom && _isDateMode) ...[
          SizedBox(height: space(4)),
          _label(p, 'تاریخ یادآور'),
          SizedBox(height: space(1.5)),
          dateField(),
        ] else if (_isCustom) ...[
          SizedBox(height: space(4)),
          _label(p, 'چند روز قبل از سررسید'),
          SizedBox(height: space(1.5)),
          stepper(),
        ],
        SizedBox(height: space(4)),
        _label(p, 'ساعت'),
        SizedBox(height: space(1.5)),
        Container(
          padding: EdgeInsets.symmetric(horizontal: space(10)),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.r3x),
            border: Border.all(color: _isDuplicate ? p.error : p['surface-outline-variant']),
          ),
          clipBehavior: Clip.antiAlias,
          child: TimePicker(
            value: (hour: time.hour, minute: time.minute),
            height: 108,
            minuteStep: 5,
            onChanged: (value) => setState(() => _draft['time'] = toTimeString(value)),
          ),
        ),
        if (_isDuplicate) ...[
          SizedBox(height: space(1.5)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(1)),
            child: Semantics(
              liveRegion: true,
              child: Text(
                  widget.daily
                      ? 'برای این ساعت یادآور دارید. ساعت را تغییر دهید.'
                      : 'برای این روز و ساعت یادآور دارید. روز یا ساعت را تغییر دهید.',
                  style: small.copyWith(color: p.error)),
            ),
          ),
        ],
        SizedBox(height: space(4)),
        Container(
          padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
          decoration: BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.r3x)),
          child: Text(
              widget.daily ? 'هر روز، ساعت ${_draft['time']}' : getReminderSentence(_draft, widget.dueNoun),
              key: const ValueKey('reminder-sentence'),
              style: small.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
        ),
        SizedBox(height: space(4)),
        // the buttons sit at the bottom of the sheet
        Row(
          children: [
            Expanded(
              child: BaseButton(
                key: const ValueKey('reminder-save'),
                isBlock: true,
                disabled: _isDuplicate,
                onPressed: _saveDraft,
                child: Text(_isEditing ? 'ذخیره تغییرات' : 'ذخیره یادآور'),
              ),
            ),
            if (_isEditing) ...[
              SizedBox(width: space(3)),
              Semantics(
                button: true,
                label: 'حذف یادآور',
                child: GestureDetector(
                  key: const ValueKey('reminder-delete'),
                  onTap: _removeDraft,
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                    child: const BaseIcon('trash-bin', size: 24, color: Colors.white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _stepButton(PoolatoColors p, String text, String label, bool enabled, VoidCallback onTap) => Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 48,
            child: Center(
              child: Text(text,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 18, color: enabled ? p.onSurface : p.disabled)),
            ),
          ),
        ),
      );

  Widget _dayStep(PoolatoColors p, int days) => Semantics(
        button: true,
        label: days < 0 ? 'روز قبل' : 'روز بعد',
        child: GestureDetector(
          onTap: () => setState(() => _draft['date'] = _shiftJalaali('${_draft['date']}', days)),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Center(
              child: Transform.flip(flipX: days < 0, child: BaseIcon('chevron-left', size: 16, color: p.onSurface)),
            ),
          ),
        ),
      );

  // before the system asks for the permission
  Widget _permission(PoolatoColors p) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(space(2), space(2), space(2), space(1)),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p['primary-container']),
                  child: BaseIcon('notification.outline', size: 30, color: p.primary),
                ),
                SizedBox(height: space(3)),
                Text('اجازه بدهید یادآورها را به شما برسانیم',
                    textAlign: TextAlign.center,
                    style: PoolatoTypography.titleSmall.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                SizedBox(height: space(3)),
                Text(
                  'برای رساندن یادآورها، پولاتو به اجازه ارسال اعلان نیاز دارد. در مرحله بعد، گوشی از شما اجازه می‌گیرد.',
                  textAlign: TextAlign.center,
                  style: PoolatoTypography.bodySmall.copyWith(height: 24 / 12, color: p.onSurfaceVariant),
                ),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          BaseButton(
              key: const ValueKey('reminder-allow'), isBlock: true, onPressed: _allowNotifications, child: const Text('ادامه')),
          SizedBox(height: space(1)),
          GestureDetector(
            onTap: _close,
            child: SizedBox(
              height: 44,
              child: Center(
                child: Text('فعلاً نه',
                    style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurfaceVariant)),
              ),
            ),
          ),
        ],
      );
}
