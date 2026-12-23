// Port of views/tools/goals/goal-entry-form.vue: records setting aside part
// of a wallet or an asset for a goal (کنار گذاشتن) or taking it back (آزاد
// کردن). Nothing moves: this only records it. The amount is checked against
// what's free in the source (set) or what this goal holds of it (unset), and
// shows what it is worth in the goal's currency today.
// A fresh sheet per open, like the Vue watcher that restarts it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_sheet_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/common/base/base_text_input_new.dart';
import '../../../components/general/date_picker.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../composables/use_goal_savings.dart';
import '../../../stores/goal/goal_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/goal_utilities.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import 'add_goal.dart' show padGoalDate;
import 'goal_delete_button.dart';
import 'goal_source_sheet.dart';

/// 'entry:saved' (with the saved entry) or 'entry:deleted'.
typedef GoalEntryResult = ({String event, Map<String, dynamic>? entry});

/// [existingEntry]: when given, the sheet edits this entry instead of adding one.
Future<GoalEntryResult?> showGoalEntryForm(
  BuildContext context, {
  required Map<String, dynamic> goal,
  Map<String, dynamic>? existingEntry,
}) {
  return showPoolatoSheet<GoalEntryResult>(
    context,
    size: const SheetSize.full(),
    isRounded: false,
    hasHandle: false,
    swipeToDismiss: false,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => GoalEntryForm(goal: goal, existingEntry: existingEntry),
  );
}

final List<TabItem> _typeTabs = [
  (key: goalEntrySet, label: goalEntryTitles['set']!),
  (key: goalEntryUnset, label: goalEntryTitles['unset']!),
];

String _formatAmountInput(Object? amount) => formatNumberWithCommas('${amount ?? ''}', assetSizeDecimals);

class GoalEntryForm extends ConsumerStatefulWidget {
  const GoalEntryForm({super.key, required this.goal, this.existingEntry});

  final Map<String, dynamic> goal;
  final Map<String, dynamic>? existingEntry;

  @override
  ConsumerState<GoalEntryForm> createState() => _GoalEntryFormState();
}

class _GoalEntryFormState extends ConsumerState<GoalEntryForm> {
  bool get _isEditing => widget.existingEntry != null;

  // the edit form starts from the entry as it is saved
  late Map<String, dynamic> _entry = _isEditing
      ? {
          'type': widget.existingEntry!['type'],
          'sourceType': widget.existingEntry!['sourceType'],
          'source': widget.existingEntry!['source'],
          'amount': _formatAmountInput(widget.existingEntry!['amount']),
          'note': widget.existingEntry!['note'] ?? '',
          'date': widget.existingEntry!['date'],
        }
      : {
          'type': goalEntrySet,
          'sourceType': '',
          'source': '',
          'amount': '',
          'note': '',
          'date': getCurrentJalaaliDateTime(),
        };

  // Held as it was when the entry was submitted: the store already counts
  // the saved entry while the button animates, which would show the amount
  // just set aside as over the limit
  num? _frozenLimit;

  bool _buttonLoading = false;
  bool _isLoadingComplete = false;

  void _set(String key, Object? value) => setState(() => _entry = {..._entry, key: value});

  String get _type => '${_entry['type']}';
  String get _source => '${_entry['source'] ?? ''}';
  bool get _hasSource => _source.isNotEmpty;
  bool get _isSet => _type == goalEntrySet;
  bool get _isAsset => _entry['sourceType'] == GoalSourceTypes.asset;
  String? get _exceptEntryId => widget.existingEntry?['id'] as String?;

  // An asset can be part of a unit (0.5 gram); a wallet amount has cents at most
  int get _decimalsAllowed => _isAsset ? assetSizeDecimals : 2;

  num get _amount {
    final n = jsNumber(removeCommas('${_entry['amount']}'));
    return n.isNaN ? 0 : n;
  }

  // a rejected value is put back by the input, which shows the model
  void _setAmount(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '').replaceFirst('٫', '.');
    final pattern = RegExp('^\\d*(\\.\\d{0,$_decimalsAllowed})?\$');
    if (!pattern.hasMatch(value) || value.length > 18) {
      setState(() {});
      return;
    }
    _set('amount', formatNumberWithCommas(value, _decimalsAllowed));
  }

  // set: what no goal has set aside yet; unset: what this goal holds
  num _limit(GoalSavings savings) {
    if (_frozenLimit != null) return _frozenLimit!;
    if (!_hasSource) return 0;
    return _isSet
        ? savings.freeAmount(_entry, exceptEntryId: _exceptEntryId)
        : savings.setAsideFrom(_entry, goalId: widget.goal['id'], exceptEntryId: _exceptEntryId);
  }

  String _amountError(num limit) {
    if (!_hasSource || !jsTruthy(_amount)) return '';
    if (_amount <= limit) return '';
    return _isSet
        ? 'بیشتر از مقدار آزاد این منبع است.'
        : 'بیشتر از مقداری است که از این منبع برای هدف کنار گذاشته شده.';
  }

  // what the amount is worth in the goal's currency, today
  num? _valueToday(GoalSavings savings) =>
      _hasSource && jsTruthy(_amount) ? savings.valueInCurrency(_entry, _amount, widget.goal['currency']) : null;

  Future<void> _openSourceSheet() async {
    final picked = await showGoalSourceSheet(
      context,
      goalId: '${widget.goal['id']}',
      entryType: _type,
      exceptEntryId: _exceptEntryId,
      selected: _hasSource ? (sourceType: '${_entry['sourceType']}', source: _source) : null,
    );
    if (picked == null) return;
    final isOtherKind = picked.sourceType != _entry['sourceType'];
    setState(() {
      _entry = {
        ..._entry,
        'sourceType': picked.sourceType,
        'source': picked.source,
        // a wallet's cents don't fit an asset's decimals and the other way round
        if (isOtherKind) 'amount': '',
      };
    });
  }

  Future<void> _openDatePicker() async {
    final p = context.palette;
    final picked = await showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) => DatePicker(
        title: 'تاریخ',
        value: '${_entry['date']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _set('date', picked);
  }

  Future<void> _saveEntry(GoalSavings savings, bool canSave) async {
    if (!canSave || _buttonLoading) return;
    final valueToday = _valueToday(savings);
    setState(() {
      _buttonLoading = true;
      _frozenLimit = _limit(savings);
    });
    final navigator = Navigator.of(context);
    try {
      final fields = {
        ..._entry,
        'goal': widget.goal['id'],
        'valueAtTime': valueToday == null ? null : jsRound(valueToday).toInt(),
      };
      final store = ref.read(goalProvider.notifier);
      final savedEntry = _isEditing
          ? await store.editGoalEntry({...widget.existingEntry!, ...fields})
          : await store.createGoalEntry(fields);
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop<GoalEntryResult>((event: 'entry:saved', entry: savedEntry));
    } catch (error) {
      // not saved: check against the sources as they are again
      if (mounted) setState(() => _frozenLimit = null);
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
    final savings = ref.watch(goalSavingsProvider);
    final selectedSource = _hasSource ? savings.sourceDetails(_entry) : null;
    final limit = _limit(savings);
    final amountError = _amountError(limit);
    final valueToday = _valueToday(savings);
    final currency = widget.goal['currency'];

    String sourceHint = '';
    if (selectedSource != null) {
      final held = '${formatAssetSize(limit > 0 ? limit : 0)} ${selectedSource.unit}';
      sourceHint = _isSet ? 'آزاد برای کنار گذاشتن: $held' : 'کنار گذاشته برای این هدف: $held';
    }

    String valueHint = '';
    if (_hasSource && jsTruthy(_amount)) {
      valueHint = valueToday == null
          ? 'قیمت این دارایی در دسترس نیست.'
          : 'معادل ${formatNumberWithCommas('${jsRound(valueToday).toInt()}')} $currency';
    }

    final canSave = _hasSource && _amount > 0 && amountError.isEmpty && jsTruthy(_entry['date']);
    final inputIconColor = p['input-icon'];

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseSheetHeader(
            title: _isEditing ? 'ویرایش تراکنش هدف' : 'ثبت تراکنش هدف',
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
                        BaseTabSwitcher(tabs: _typeTabs, value: _type, onChanged: (v) => _set('type', v)),
                        SizedBox(height: space(5)),
                        Text(
                          _isSet
                              ? 'پول یا دارایی همان‌جا که هست می‌ماند؛ فقط مشخص می‌کنید که این مقدار برای این هدف کنار گذاشته شده.'
                              : 'این مقدار دیگر برای این هدف کنار گذاشته نیست و دوباره آزاد می‌شود.',
                          style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariantLow),
                        ),
                        SizedBox(height: space(5) + space(2)),
                        // a read-only field that opens the source picker
                        BaseTextInputNew(
                          name: 'goalEntrySource',
                          readOnly: true,
                          onTap: _openSourceSheet,
                          label: _isSet ? 'کنار گذاشتن از' : 'آزاد کردن از',
                          placeholder: 'انتخاب کیف پول یا دارایی',
                          value: selectedSource?.name ?? '',
                          onChanged: (_) {},
                          hint: sourceHint,
                          append: RotatedBox(
                            quarterTurns: 3,
                            child: BaseIcon('arrow-left', size: 18, color: inputIconColor),
                          ),
                        ),
                        SizedBox(height: space(5)),
                        BaseTextInputNew(
                          name: 'goalEntryAmount',
                          label: 'مقدار',
                          direction: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          placeholder: '0',
                          value: '${_entry['amount'] ?? ''}',
                          isError: amountError.isNotEmpty,
                          hint: amountError.isNotEmpty ? amountError : valueHint,
                          onChanged: _setAmount,
                          append: Text(
                            jsTruthy(selectedSource?.unit) ? selectedSource!.unit : 'واحد',
                            softWrap: false,
                            style: PoolatoTypography.bodyMedium.copyWith(color: inputIconColor),
                          ),
                        ),
                        SizedBox(height: space(5)),
                        // a read-only field that opens the date picker
                        BaseTextInputNew(
                          name: 'goalEntryDate',
                          readOnly: true,
                          onTap: _openDatePicker,
                          label: 'تاریخ',
                          value: jsTruthy(_entry['date']) ? padGoalDate('${_entry['date']}') : '',
                          onChanged: (_) {},
                          append: BaseIcon('calendar.outline', size: 20, color: inputIconColor),
                        ),
                        SizedBox(height: space(5)),
                        BaseTextInputNew(
                          name: 'goalEntryNote',
                          label: 'توضیحات',
                          placeholder: _isSet ? 'مثلا: پاداش آخر سال' : 'مثلا: برای تعمیر ماشین لازم شد',
                          clearable: true,
                          value: '${_entry['note'] ?? ''}',
                          onChanged: (v) => _set('note', v),
                        ),
                        SizedBox(height: space(5)),
                        const Spacer(),
                        Padding(
                          padding: EdgeInsets.only(top: space(4)),
                          child: Row(
                            children: [
                              Expanded(
                                child: BaseButton(
                                  key: const ValueKey('goal-entry-submit'),
                                  isBlock: true,
                                  isLoading: _buttonLoading,
                                  disabled: !canSave,
                                  loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                                  onPressed: () => _saveEntry(savings, canSave),
                                  child: Text(_isEditing ? 'ویرایش تراکنش' : 'ثبت تراکنش'),
                                ),
                              ),
                              if (_isEditing) ...[
                                SizedBox(width: space(4)),
                                GoalDeleteButton(
                                  entry: widget.existingEntry,
                                  onDeleted: () =>
                                      Navigator.of(context).pop<GoalEntryResult>((event: 'entry:deleted', entry: null)),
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
}
