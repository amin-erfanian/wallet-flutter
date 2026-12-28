// Port of components/view-component/tools/debt/debt-due-sheet.vue: adds a
// settlement due date to a contact, or (with [existingDue]) edits or
// deletes one of theirs. The date (with a day back / forward), an optional
// amount in the main currency, a note and the due's reminders (target
// { type: 'debt', id: due.id }).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../services/reminder_scheduler.dart';
import '../../../../stores/contacts/contacts_notifier.dart';
import '../../../../stores/reminder/reminder_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../../utilities/reminder_utilities.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../general/date_picker.dart';
import '../../../general/loading_circle_tick.dart';
import '../../reminder/reminders_field.dart';

Future<void> showDebtDueSheet(
  BuildContext context, {
  required Map<String, dynamic>? contact,
  Map<String, dynamic>? existingDue,
}) =>
    showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => DebtDueSheet(contact: contact, existingDue: existingDue),
    );

String _generateDueId() {
  const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
  final random = Random();
  final suffix = List.generate(8, (_) => chars[random.nextInt(chars.length)]).join();
  return 'due-${DateTime.now().millisecondsSinceEpoch}-$suffix';
}

class DebtDueSheet extends ConsumerStatefulWidget {
  const DebtDueSheet({super.key, required this.contact, this.existingDue});

  final Map<String, dynamic>? contact;

  /// When given, the sheet edits this due date instead of adding one.
  final Map<String, dynamic>? existingDue;

  @override
  ConsumerState<DebtDueSheet> createState() => _DebtDueSheetState();
}

class _DebtDueSheetState extends ConsumerState<DebtDueSheet> {
  static final _amountPattern = RegExp(r'^(?!0)[0-9]*$');

  bool get _isEditing => widget.existingDue != null;

  // the amount is typed in the main currency and saved with it; a saved one
  // in the other one of toman and rial opens in the main one
  String get _mainCurrencyName {
    final name = ref.read(mainCurrencyProvider).mainCurrency?['name'];
    return jsTruthy(name) ? '$name' : 'تومان';
  }

  String _toShownAmount(Map<String, dynamic> due) {
    final n = jsNumber(removeCommas('${due['amount'] ?? ''}'));
    final number = n.isNaN ? 0 : n;
    if (number == 0) return '';
    final currency = jsTruthy(due['currency']) ? due['currency'] : _mainCurrencyName;
    final shown = jsNumber(ref.read(mainCurrencyProvider).toMainUnit(number, currency).amount);
    return formatNumberWithCommas(jsNumberToString(jsNum(jsRound(shown * 100) / 100)));
  }

  // a due from before ids gets one, so its reminders have a target
  late final Map<String, dynamic> _due = widget.existingDue != null
      ? {
          'description': '',
          ...widget.existingDue!,
          'id': jsTruthy(widget.existingDue!['id']) ? widget.existingDue!['id'] : _generateDueId(),
          'amount': _toShownAmount(widget.existingDue!),
        }
      : {
          'id': _generateDueId(),
          'date': getCurrentJalaaliDateTime(),
          'amount': '',
          'currency': '',
          'description': '',
        };

  // the due's reminders as the form shows them; saved with the due, which
  // is their target
  late List<Map<String, dynamic>> _reminders = _isEditing
      ? [
          for (final r in ref.read(reminderProvider).remindersOf('debt', _due['id']))
            {
              'id': r['id'],
              'offsetDays': r['offsetDays'],
              'time': r['time'],
              if (r['date'] != null) 'date': r['date'],
            },
        ]
      : [];

  late final TextEditingController _amount = TextEditingController(text: '${_due['amount']}');
  late final TextEditingController _description = TextEditingController(text: '${_due['description'] ?? ''}');

  bool _isSaving = false;
  bool _isSaveComplete = false;
  bool _isDeleting = false;
  bool _isDeleteComplete = false;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  void _setAmount(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    if (_amountPattern.hasMatch(value) && value.length <= 15) {
      _due['amount'] = value.isNotEmpty ? formatNumberWithCommas(value) : '';
    }
    // keeps the field as the state says, also after a refused character
    final shown = '${_due['amount']}';
    if (_amount.text != shown) {
      _amount.value = TextEditingValue(text: shown, selection: TextSelection.collapsed(offset: shown.length));
    }
  }

  void _shiftDate(int days) {
    final p = '${_due['date']}'.split('/').map((s) => int.tryParse(s) ?? 0).toList();
    final next = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
    setState(() => _due['date'] = '${next.jy}/${next.jm}/${next.jd}');
  }

  Future<void> _openDatePicker() async {
    final picked = await showPoolatoSheet<String>(
      context,
      builder: (sheetContext) => DatePicker(
        value: '${_due['date']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null && mounted) setState(() => _due['date'] = picked);
  }

  // older contacts may keep a single due as an object
  List<Map<String, dynamic>> _contactDues() {
    final dues = widget.contact?['dues'];
    if (dues is List) return [for (final d in dues) if (d is Map) Map<String, dynamic>.from(d)];
    if (dues is Map) return [Map<String, dynamic>.from(dues)];
    return [];
  }

  /// The free limit is of the contact, not of each due date.
  int _otherRemindersCount() {
    final state = ref.watch(reminderProvider);
    return _contactDues()
        .where((d) => d['id'] != null && d['id'] != _due['id'])
        .fold(0, (count, d) => count + state.remindersOf('debt', d['id']).length);
  }

  // the edited due among the contact's, also one from before ids
  bool _isEditedDue(Map<String, dynamic> item) {
    final existing = widget.existingDue!;
    return jsTruthy(existing['id']) ? item['id'] == existing['id'] : const DeepEq().equals(item, existing);
  }

  Future<void> _saveDue() async {
    final contact = widget.contact;
    if (contact == null || !jsTruthy(_due['date']) || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    try {
      final amount = removeCommas('${_due['amount'] ?? ''}') ?? '';
      final saved = <String, dynamic>{
        ..._due,
        'amount': amount,
        'currency': amount.isNotEmpty ? _mainCurrencyName : '',
        'description': '${_due['description'] ?? ''}'.trim(),
      };
      final dues = _isEditing
          ? [for (final item in _contactDues()) _isEditedDue(item) ? saved : item]
          : [..._contactDues(), saved];
      await ref.read(contactsProvider.notifier).editContact({...contact, 'dues': dues});
      await ref.read(reminderProvider.notifier).setTargetReminders({'type': 'debt', 'id': saved['id']}, _reminders);
      // a new date moves the reminders even when they didn't change
      rescheduleReminders();
      if (mounted) setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  Future<void> _deleteDue() async {
    final contact = widget.contact;
    final existing = widget.existingDue;
    if (contact == null || existing == null || _isDeleting) return;
    setState(() => _isDeleting = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(contactsProvider.notifier).deleteContactDue(contact, existing);
      if (mounted) setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _isDeleteComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final inputText = PoolatoTypography.bodyMedium.copyWith(color: p['input-text']);
    BoxDecoration box() => BoxDecoration(
          border: Border.all(color: p['surface-outline-variant']),
          borderRadius: BorderRadius.circular(Radii.r3x),
        );
    OutlineInputBorder border(Color color) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.r3x), borderSide: BorderSide(color: color));

    Widget field(Widget fieldLabel, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [fieldLabel, SizedBox(height: space(1.5)), child],
        );

    Widget stepButton(String key, String semantics, Widget icon, VoidCallback onTap) => Semantics(
          button: true,
          label: semantics,
          child: GestureDetector(
            key: ValueKey(key),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(width: 32, height: 32, child: Center(child: icon)),
          ),
        );

    // scrolls when the keyboard leaves it less room
    return SingleChildScrollView(
      child: Container(
      color: p.surfaceContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(space(5), space(5), space(5), 0),
            child: Text('سررسید تسویه', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(5)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field(
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'تاریخ '),
                    TextSpan(text: '*', style: TextStyle(color: p.error)),
                  ]), style: label),
                  Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
                    decoration: box(),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            key: const ValueKey('due-date'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _openDatePicker,
                            child: Row(
                              children: [
                                BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                                SizedBox(width: space(2)),
                                Flexible(child: Text(formatJalaaliFullDate('${_due['date']}'), style: inputText)),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: space(1)),
                        // RTL: right goes back a day, left goes forward
                        stepButton('due-date-prev', 'روز قبل',
                            Transform.flip(flipX: true, child: BaseIcon('chevron-left', size: 16, color: p.onSurface)),
                            () => _shiftDate(-1)),
                        SizedBox(width: space(1)),
                        stepButton('due-date-next', 'روز بعد', BaseIcon('chevron-left', size: 16, color: p.onSurface),
                            () => _shiftDate(1)),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: space(4)),
                // optional: how much is due on that date, in the main currency
                field(
                  Text('مبلغ', style: label),
                  Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: EdgeInsets.symmetric(horizontal: space(3.5)),
                    decoration: box(),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('due-amount'),
                            controller: _amount,
                            keyboardType: TextInputType.number,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.left,
                            onChanged: _setAmount,
                            style: inputText,
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isCollapsed: true,
                              hintText: '0',
                              hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
                            ),
                          ),
                        ),
                        SizedBox(width: space(2)),
                        Text(_mainCurrencyName, style: label),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: space(4)),
                field(
                  Text('یادداشت', style: label),
                  TextField(
                    key: const ValueKey('due-description'),
                    controller: _description,
                    minLines: 2,
                    maxLines: 2,
                    onChanged: (v) => _due['description'] = v,
                    style: inputText,
                    decoration: InputDecoration(
                      hintText: 'مثلا ۱ میلیون از بدهی رو باید در این تاریخ بدم',
                      hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
                      contentPadding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
                      enabledBorder: border(p['surface-outline-variant']),
                      focusedBorder: border(p.primary),
                    ),
                  ),
                ),
                SizedBox(height: space(4)),
                RemindersField(
                  reminders: _reminders,
                  onChanged: (list) => setState(() => _reminders = list),
                  subtitle: getDueReminderSubtitle(widget.contact, _due),
                  dueNoun: 'تسویه',
                  dueDate: '${_due['date']}',
                  otherCount: _otherRemindersCount(),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(space(5), space(2), space(5), space(5)),
            child: Row(
              children: [
                Expanded(
                  child: BaseButton(
                    key: const ValueKey('due-submit'),
                    isBlock: true,
                    isLoading: _isSaving,
                    loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                    onPressed: _saveDue,
                    child: const Text('ذخیره'),
                  ),
                ),
                if (_isEditing) ...[
                  SizedBox(width: space(3)),
                  Semantics(
                    button: true,
                    label: 'حذف سررسید',
                    child: GestureDetector(
                      key: const ValueKey('due-delete'),
                      onTap: _deleteDue,
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                        child: _isDeleting
                            ? LoadingCircleTick(isLoadingComplete: _isDeleteComplete)
                            : const BaseIcon('trash-bin', size: 24, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
