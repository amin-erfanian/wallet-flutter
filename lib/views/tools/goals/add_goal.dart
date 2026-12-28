// Port of views/tools/goals/add-goal.vue: the add / edit goal sheet (full,
// square, no handle, no swipe). The goal's icon on a tenth of its colour
// (tap: icon and colour sheet), the title, the target amount with its
// currency (any currency), the target date (date picker sheet); the submit
// button, plus the delete button when editing.
// A fresh sheet per open, like the Vue resetOnClose.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_sheet_header.dart';
import '../../../components/common/base/base_text_input_new.dart';
import '../../../components/general/date_picker.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../components/shared/currencies_bottom_sheet_component.dart';
import '../../../components/shared/icon_palette_bottom_sheet_component.dart';
import '../../../composables/use_main_currency.dart';
import '../../../stores/goal/goal_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import '../../add_resource/resource_form_parts.dart' show InputSideBox, PickerChevron;
import 'goal_delete_button.dart';

/// What the sheet did: 'goal:added', 'goal:updated' (with the saved goal) or
/// 'goal:deleted'.
typedef AddGoalResult = ({String event, Map<String, dynamic>? goal});

/// [existingGoal]: when given, the sheet edits this goal instead of adding one.
Future<AddGoalResult?> showAddGoal(BuildContext context, {Map<String, dynamic>? existingGoal}) {
  return showPoolatoSheet<AddGoalResult>(
    context,
    size: const SheetSize.full(),
    isRounded: false,
    hasHandle: false,
    swipeToDismiss: false,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => AddGoal(existingGoal: existingGoal),
  );
}

/// "1405/8/8" -> "1405/08/08", like the transaction date field.
String padGoalDate(String date) {
  final parts = date.split('/');
  if (parts.length < 3) return date;
  return '${parts[0]}/${parts[1].padLeft(2, '0')}/${parts[2].padLeft(2, '0')}';
}

class AddGoal extends ConsumerStatefulWidget {
  const AddGoal({super.key, this.existingGoal});

  final Map<String, dynamic>? existingGoal;

  @override
  ConsumerState<AddGoal> createState() => _AddGoalState();
}

class _AddGoalState extends ConsumerState<AddGoal> {
  final String _today = getCurrentJalaaliDateTime();

  bool get _isEditing => widget.existingGoal != null;

  late Map<String, dynamic> _goal = _isEditing ? _fromExistingGoal(widget.existingGoal!) : _createGoal();

  bool _buttonLoading = false;
  bool _isLoadingComplete = false;

  Map<String, dynamic> _createGoal() {
    final mainName = ref.read(mainCurrencyProvider).mainCurrency?['name'];
    return {
      'title': '',
      'targetAmount': '',
      'currency': jsTruthy(mainName) ? '$mainName' : 'تومان',
      'date': '',
      'icon': 'wallet',
      'color': 'powder-blue',
    };
  }

  // the edit form starts from the goal as it is saved, a goal in the other
  // one of toman and rial in the main one (and saved so: its entries keep
  // their own units)
  Map<String, dynamic> _fromExistingGoal(Map<String, dynamic> existing) {
    final shown = ref.read(mainCurrencyProvider).toMainUnit(existing['targetAmount'] ?? 0, existing['currency']);
    final n = jsNumber(shown.amount);
    return {
      'title': existing['title'],
      'targetAmount': jsTruthy(existing['targetAmount'])
          ? formatNumberWithCommas(jsNumberToString(jsNum(jsRound((n.isNaN ? 0 : n) * 100) / 100)))
          : '',
      'currency': shown.currency,
      'date': existing['date'],
      'icon': existing['icon'],
      'color': existing['color'],
    };
  }

  void _set(String key, Object? value) => setState(() => _goal = {..._goal, key: value});

  static final RegExp _allowed = RegExp(r'^(?!0)[0-9]*$');

  // a rejected value is put back by the input, which shows the model
  void _setTargetAmount(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    if (!_allowed.hasMatch(value) || value.length > 15) {
      setState(() {});
      return;
    }
    _set('targetAmount', formatNumberWithCommas(value));
  }

  String get _title => '${_goal['title'] ?? ''}';
  String get _date => '${_goal['date'] ?? ''}';

  bool get _canSave =>
      _title.trim().isNotEmpty &&
      jsNumber(removeCommas(_goal['targetAmount'])) > 0 &&
      jsTruthy(_goal['currency']) &&
      _date.isNotEmpty;

  Future<void> _openAppearance() => showIconPaletteBottomSheet(
        context,
        title: 'شخصی سازی ظاهر هدف',
        selectedIcon: '${_goal['icon']}',
        selectedColor: '${_goal['color']}',
        onIcon: (v) => _set('icon', v),
        onColor: (v) => _set('color', v),
      );

  Future<void> _openCurrencies() async {
    final currency = await showCurrenciesBottomSheet(context);
    if (currency != null) _set('currency', currency['name']);
  }

  Future<void> _openDatePicker() async {
    final p = context.palette;
    final picked = await showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) => DatePicker(
        title: 'تاریخ هدف',
        value: _date.isNotEmpty ? _date : _today,
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _set('date', picked);
  }

  Future<void> _saveGoal() async {
    if (!_canSave || _buttonLoading) return;
    setState(() => _buttonLoading = true);
    final navigator = Navigator.of(context);
    try {
      final store = ref.read(goalProvider.notifier);
      final savedGoal = _isEditing
          ? await store.editGoal({...widget.existingGoal!, ..._goal})
          : await store.createGoal(_goal);
      final oldCurrency = widget.existingGoal?['currency'];
      if (_isEditing && savedGoal['currency'] != oldCurrency) {
        final rate = ref.read(mainCurrencyProvider).convertToCurrency(1, oldCurrency, savedGoal['currency']);
        await store.convertGoalEntryValues(savedGoal['id'], rate);
      }
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop<AddGoalResult>((event: _isEditing ? 'goal:updated' : 'goal:added', goal: savedGoal));
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _buttonLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = p.icon('${_goal['color']}');

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseSheetHeader(
            title: _isEditing ? 'ویرایش هدف مالی' : 'افزودن هدف مالی',
            backgroundColor: p.surfaceContainer,
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(10)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _appearance(p, color),
                        SizedBox(height: space(9)),
                        BaseTextInputNew(
                          name: 'goalTitle',
                          label: 'عنوان هدف',
                          placeholder: 'مثلا: خرید ماشین',
                          clearable: true,
                          value: _title,
                          onChanged: (v) => _set('title', v),
                        ),
                        SizedBox(height: space(5)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: BaseTextInputNew(
                                name: 'targetAmount',
                                label: 'مبلغ مورد نیاز',
                                direction: TextDirection.ltr,
                                keyboardType: TextInputType.number,
                                placeholder: formatNumberWithCommas('1000000000'),
                                value: '${_goal['targetAmount'] ?? ''}',
                                onChanged: _setTargetAmount,
                              ),
                            ),
                            SizedBox(width: space(2)),
                            // a goal can be in any currency
                            InputSideBox(
                              key: const ValueKey('goal-currency'),
                              semanticLabel: 'واحد پولی',
                              onTap: _openCurrencies,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${_goal['currency'] ?? ''}',
                                      style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text'])),
                                  const PickerChevron(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: space(5)),
                        // a read-only field that opens the date picker
                        BaseTextInputNew(
                          name: 'goalDate',
                          readOnly: true,
                          onTap: _openDatePicker,
                          label: 'تاریخ هدف',
                          placeholder: padGoalDate(_today),
                          value: _date.isNotEmpty ? padGoalDate(_date) : '',
                          onChanged: (_) {},
                          append: BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                        ),
                        SizedBox(height: space(9)),
                        const Spacer(),
                        Padding(
                          padding: EdgeInsets.only(top: space(4)),
                          child: Row(
                            children: [
                              Expanded(
                                child: BaseButton(
                                  key: const ValueKey('goal-submit'),
                                  isBlock: true,
                                  isLoading: _buttonLoading,
                                  disabled: !_canSave,
                                  loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                                  onPressed: _saveGoal,
                                  child: Text(_isEditing ? 'ویرایش هدف' : 'افزودن هدف'),
                                ),
                              ),
                              if (_isEditing) ...[
                                SizedBox(width: space(4)),
                                GoalDeleteButton(
                                  goal: widget.existingGoal,
                                  onDeleted: () =>
                                      Navigator.of(context).pop<AddGoalResult>((event: 'goal:deleted', goal: null)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // the goal's icon on a tenth of its color; the pen badge marks it as editable
  Widget _appearance(PoolatoColors p, Color color) {
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'تغییر آیکون و رنگ',
          child: GestureDetector(
            key: const ValueKey('goal-appearance'),
            onTap: _openAppearance,
            child: SizedBox(
              width: 80,
              height: 80,
              child: Stack(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.ease,
                    width: 80,
                    height: 80,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.1)),
                    child: BaseIcon('${_goal['icon']}', key: ValueKey(_goal['icon']), size: 40, color: color),
                  ),
                  // right: 0; bottom: 0
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.surfaceContainer,
                        border: Border.all(color: p.primary),
                      ),
                      child: BaseIcon('pen-2.outline', size: 16, color: p.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: space(2)),
        Text('تغییر آیکون و رنگ', style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow)),
      ],
    );
  }
}
