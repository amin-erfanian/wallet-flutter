// Port of components/view-component/budget/edit-budget-amount.vue (80%
// sheet): a budget's amount and source (currency), then ثبت.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../stores/budgets/budget_notifier.dart';
import '../../../theme/typography.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../general/loading_circle_tick.dart';
import '../add_transaction/multi_resource_selection.dart';
import 'add_budget.dart';

Future<void> showEditBudgetAmount(BuildContext context, {required Map<String, dynamic> budget}) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.percent(80),
      builder: (_) => EditBudgetAmount(budget: budget),
    );

class EditBudgetAmount extends ConsumerStatefulWidget {
  const EditBudgetAmount({super.key, required this.budget});

  final Map<String, dynamic> budget;

  @override
  ConsumerState<EditBudgetAmount> createState() => _EditBudgetAmountState();
}

class _EditBudgetAmountState extends ConsumerState<EditBudgetAmount> {
  late Map<String, dynamic> _budget = {...widget.budget};
  bool _isLoading = false;
  bool _isLoadingComplete = false;

  void _set(String key, Object? value) => setState(() => _budget = {..._budget, key: value});

  Future<void> _pickSource() async {
    final currency = await showMultiResourceSelection(context, currency: _budget['currency'] as String?);
    if (currency != null) _set('currency', currency);
  }

  Future<void> _saveBudget() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(budgetProvider.notifier).updateBudget({..._budget}..remove('expanded'));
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
    final text = PoolatoTypography.bodyMedium.copyWith(color: const Color(0xFF7A7A7A));
    return Column(
      children: [
        BudgetAmountHeader(
          title: 'ویرایش سقف بودجه',
          amount: '${_budget['amount'] ?? ''}',
          currency: _budget['currency'],
          onAmount: (v) => _set('amount', v),
          onClose: () => Navigator.of(context).pop(),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  children: [
                    BudgetSheetRow(
                      key: const ValueKey('budget-source'),
                      label: 'منبع بودجه:',
                      onTap: _pickSource,
                      child: Text(budgetResourcesText(_budget['currency'])),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
                      child: Text.rich(
                        const TextSpan(children: [
                          TextSpan(text: 'شما در حال ویرایش سقف و منبع بودجه خود هستید.\n'),
                          TextSpan(text: 'لطفا بعد از انتخاب سقف جدید روی دکمه ثبت کلیک کنید.'),
                        ]),
                        textAlign: TextAlign.justify,
                        style: text,
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
                      child: BaseButton(
                        key: const ValueKey('budget-edit-submit'),
                        isBlock: true,
                        isLoading: _isLoading,
                        loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                        onPressed: _saveBudget,
                        child: const Text('ثبت'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
