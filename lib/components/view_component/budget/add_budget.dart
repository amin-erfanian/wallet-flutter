// Port of components/view-component/budget/add-budget.vue (2.0): a full page
// (closed by its back button, not by swiping it down). The limit (tapping it
// clears it; digits only, no leading zero, at most 12) in the wallets' first
// currency, the category (a box opening the category sheet with "all
// categories" on top, and frequent badges below it), the source (a
// currency's transactions, from the source sheet) and a note.
// [BudgetFormPage] is shared with edit-budget-amount.vue, which has the same
// page without the note.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../stores/budgets/budget_notifier.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_icon.dart';
import '../../common/base/base_return_header.dart';
import '../../general/loading_circle_tick.dart';
import '../../shared/category_bottom_sheet_component.dart';
import '../../shared/frequent_categories_component.dart';
import 'budget_source_sheet.dart';

/// validateNumberInput: digits only (Persian ones too), no leading zero, at
/// most 12; null when refused.
String? acceptBudgetAmount(String raw) {
  final value = persianToEnglishDigits(removeCommas(raw) ?? '');
  if (!RegExp(r'^(?!0)[0-9]*$').hasMatch(value) || value.length > 12) return null;
  return formatNumberWithCommas(value);
}

/// "همه‌ی تراکنش‌های تومانی" (budgetResources).
String budgetResourcesText(Object? currency) => jsTruthy(currency) ? 'همه‌ی تراکنش‌های $currencyی' : '';

/// A full-height page sheet, as the budget forms open.
Future<T?> showBudgetPage<T>(BuildContext context, WidgetBuilder builder) => showPoolatoSheet<T>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      swipeToDismiss: false,
      hasHandle: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: builder,
    );

/// The budget form page (.add-budget): the header, the limit, category and
/// source fields, an optional note or hint, and the submit button pinned
/// under the fields. The budget Map is the caller's; changes go through
/// [onChanged].
class BudgetFormPage extends StatefulWidget {
  const BudgetFormPage({
    super.key,
    required this.title,
    required this.budget,
    required this.onChanged,
    required this.submitText,
    required this.onSubmit,
    required this.onClose,
    this.isLoading = false,
    this.isLoadingComplete = false,
    this.hasDescription = false,
    this.hint,
  });

  final String title;
  final Map<String, dynamic> budget;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final String submitText;
  final VoidCallback onSubmit;
  final VoidCallback onClose;
  final bool isLoading;
  final bool isLoadingComplete;
  final bool hasDescription;
  final String? hint;

  @override
  State<BudgetFormPage> createState() => _BudgetFormPageState();
}

class _BudgetFormPageState extends State<BudgetFormPage> {
  late final TextEditingController _amount = TextEditingController(text: _shownAmount);
  late final TextEditingController _description =
      TextEditingController(text: '${widget.budget['description'] ?? ''}');

  String get _shownAmount => formatNumberWithCommas(widget.budget['amount'] ?? '');

  @override
  void didUpdateWidget(BudgetFormPage old) {
    super.didUpdateWidget(old);
    // a refused value is put back: the input shows the model
    final shown = _shownAmount;
    if (_amount.text != shown) {
      _amount.value = TextEditingValue(text: shown, selection: TextSelection.collapsed(offset: shown.length));
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  void _set(String key, Object? value) => widget.onChanged({...widget.budget, key: value});

  void _input(String raw) {
    final accepted = acceptBudgetAmount(raw);
    if (accepted != null) {
      _set('amount', accepted);
    } else {
      final shown = _shownAmount;
      _amount.value = TextEditingValue(text: shown, selection: TextSelection.collapsed(offset: shown.length));
    }
  }

  Future<void> _pickCategory() async {
    final picked = await showCategoryBottomSheet(
      context,
      type: 'expense',
      hasAllOption: true,
      selectedCategory: widget.budget['category'] as Map<String, dynamic>?,
      // managing categories closes the form too
      onManage: widget.onClose,
    );
    if (picked != null) _set('category', picked);
  }

  Future<void> _pickSource() async {
    final currency = await showBudgetSourceSheet(context, currency: widget.budget['currency']);
    if (currency != null) _set('currency', currency);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final category = widget.budget['category'] as Map?;
    final inputText = p['input-text'];

    Widget field(Widget labelWidget, List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [labelWidget, SizedBox(height: space(1.5)), ...children],
        );

    Widget box({required Key key, required String text, required bool empty, required VoidCallback onTap}) =>
        GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
            decoration: BoxDecoration(
              border: Border.all(color: p['surface-outline-variant']),
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: PoolatoTypography.bodyMedium.copyWith(color: empty ? p['input-placeholder'] : inputText),
                  ),
                ),
                SizedBox(width: space(1)),
                // the list opens to the side
                BaseIcon('chevron-left', size: 16, color: p.onSurface),
              ],
            ),
          ),
        );

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseReturnHeader(title: widget.title, headerColor: p.surfaceContainer, onReturn: widget.onClose),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(space(4), space(1), space(4), space(4)),
                  children: [
                    // the limit
                    Container(
                      padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
                      decoration: BoxDecoration(
                        color: p['primary-container'],
                        borderRadius: BorderRadius.circular(Radii.r3x),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('سقف بودجه',
                                    style: PoolatoTypography.bodySmall.copyWith(color: p['on-primary-container'])),
                                SizedBox(height: space(1)),
                                TextField(
                                  key: const ValueKey('budget-amount'),
                                  controller: _amount,
                                  autofocus: true,
                                  onTap: () => _set('amount', ''),
                                  onChanged: _input,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [LengthLimitingTextInputFormatter(20)],
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontFamily: kFontFamily,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    height: 28 / 20,
                                    color: p.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    isCollapsed: true,
                                    hintText: '0',
                                    hintStyle: TextStyle(
                                      fontFamily: kFontFamily,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: p.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: space(3)),
                          Container(
                            height: 32,
                            constraints: const BoxConstraints(minWidth: 68),
                            padding: EdgeInsets.symmetric(horizontal: space(3)),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: p.surfaceContainer,
                              borderRadius: BorderRadius.circular(space(2)),
                            ),
                            child: Text(
                              '${widget.budget['currency'] ?? ''}',
                              key: const ValueKey('budget-currency'),
                              style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: space(4)),
                    field(
                      Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'دسته‌بندی '),
                          TextSpan(text: '*', style: TextStyle(color: p.error)),
                        ]),
                        style: label,
                      ),
                      [
                        box(
                          key: const ValueKey('budget-category'),
                          text: jsTruthy(category?['name']) ? '${category!['name']}' : 'انتخاب دسته‌بندی',
                          empty: category == null,
                          onTap: _pickCategory,
                        ),
                        // all categories, then the ones used most
                        Padding(
                          padding: EdgeInsets.only(top: space(1.5)),
                          child: FrequentCategories(
                            type: 'expense',
                            hasAllOption: true,
                            selectedCategory: category == null ? null : Map<String, dynamic>.from(category),
                            onSelect: (c) => _set('category', c),
                            inset: space(4),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: space(4)),
                    field(Text('منبع بودجه', style: label), [
                      box(
                        key: const ValueKey('budget-source'),
                        text: budgetResourcesText(widget.budget['currency']),
                        empty: false,
                        onTap: _pickSource,
                      ),
                    ]),
                    if (widget.hasDescription) ...[
                      SizedBox(height: space(4)),
                      field(Text('یادداشت', style: label), [
                        TextField(
                          key: const ValueKey('budget-description'),
                          controller: _description,
                          minLines: 2,
                          maxLines: 2,
                          onChanged: (v) => _set('description', v),
                          style: PoolatoTypography.bodyMedium.copyWith(color: inputText),
                          decoration: InputDecoration(
                            hintText: 'مثلاً خرید ماهانهٔ خانه',
                            hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
                            contentPadding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(Radii.r3x),
                              borderSide: BorderSide(color: p['surface-outline-variant']),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(Radii.r3x),
                              borderSide: BorderSide(color: p.primary),
                            ),
                          ),
                        ),
                      ]),
                    ],
                    if (widget.hint != null) ...[
                      SizedBox(height: space(4)),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: space(1)),
                        child: Text(widget.hint!, style: label),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // pinned under the fields
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Padding(
                padding: EdgeInsets.fromLTRB(space(4), space(3.5), space(4), space(5)),
                child: BaseButton(
                  key: const ValueKey('budget-submit'),
                  isBlock: true,
                  isLoading: widget.isLoading,
                  loading: LoadingCircleTick(isLoadingComplete: widget.isLoadingComplete),
                  onPressed: widget.onSubmit,
                  child: Text(widget.submitText),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// [period]: the budget filter's dates.
Future<void> showAddBudget(BuildContext context, {required Map<String, dynamic> period}) =>
    showBudgetPage<void>(context, (_) => AddBudget(period: period));

class AddBudget extends ConsumerStatefulWidget {
  const AddBudget({super.key, required this.period});

  final Map<String, dynamic> period;

  @override
  ConsumerState<AddBudget> createState() => _AddBudgetState();
}

class _AddBudgetState extends ConsumerState<AddBudget> {
  late Map<String, dynamic> _budget = {
    'category': null,
    'type': 'expense',
    'amount': '',
    'date': null,
    'currency': _firstCurrency(),
    'description': '',
    'resourceType': 'currency',
  };

  bool _isLoading = false;
  bool _isLoadingComplete = false;

  Object? _firstCurrency() {
    final groups = ref.read(currencyGroupsProvider);
    return groups.isEmpty ? null : groups.first.currency;
  }

  Future<void> _saveBudget() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(budgetProvider.notifier).addBudget({..._budget, 'date': widget.period});
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // the first currency once the wallets are there (not during a build)
    ref.listen(currencyGroupsProvider.select((g) => g.length), (_, length) {
      if (length == 0) return;
      Future.microtask(() {
        if (mounted) setState(() => _budget = {..._budget, 'currency': ref.read(currencyGroupsProvider).first.currency});
      });
    });
    return BudgetFormPage(
      title: 'افزودن بودجه',
      budget: _budget,
      onChanged: (b) => setState(() => _budget = b),
      hasDescription: true,
      submitText: 'ثبت بودجه',
      isLoading: _isLoading,
      isLoadingComplete: _isLoadingComplete,
      onSubmit: _saveBudget,
      onClose: () => Navigator.of(context).pop(),
    );
  }
}
