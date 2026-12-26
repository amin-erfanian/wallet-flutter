// Port of views/tools/debt/edit-debt/edit-debt.vue: the add form editing a
// saved debt or claim, with a delete (after a confirmation). The saved debt
// in the form's shape: its contact as the resource, its `due` (the day it
// happened) as the date. A rial debt opens in toman while toman is the main
// currency (and back), and is saved so: one money in two units, the
// balances stay the same.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../components/common/base/base_bottom_sheet.dart';
import '../../../../components/general/confirmation_modal.dart';
import '../../../../composables/use_main_currency.dart';
import '../../../../stores/contacts/contacts_notifier.dart';
import '../../../../stores/debt/debt_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../add_debt/main_component.dart';

Future<void> showEditDebt(BuildContext context, Map<String, dynamic> debt) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => EditDebtView(debt: debt),
    );

class EditDebtView extends ConsumerStatefulWidget {
  const EditDebtView({super.key, required this.debt});

  final Map<String, dynamic> debt;

  @override
  ConsumerState<EditDebtView> createState() => _EditDebtViewState();
}

class _EditDebtViewState extends ConsumerState<EditDebtView> {
  late Map<String, dynamic> _form = () {
    final debt = widget.debt;
    final hasAmount = debt['amount'] != null;
    final shown = ref.read(mainCurrencyProvider).toMainUnit(hasAmount ? debt['amount'] : 0, debt['currency']);
    final shownAmount = shown.amount;
    return <String, dynamic>{
      'type': debt['type'] == 'claim' ? 'claim' : 'debt',
      'amount': hasAmount ? formatNumberWithCommas(shownAmount is num ? jsNumberToString(shownAmount) : '$shownAmount') : '',
      'currency': shown.currency ?? '',
      'resource': ref.read(contactsProvider).contactById(debt['contact']),
      'date': debt['due'],
      'description': debt['description'] ?? '',
    };
  }();

  bool _buttonLoading = false;
  bool _isLoadingComplete = false;
  bool _deleteLoading = false;
  bool _isDeleteComplete = false;

  Future<void> _handleEditDebt() async {
    if (_buttonLoading) return;
    setState(() => _buttonLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(debtProvider.notifier).editDebt({
        ...widget.debt,
        'type': _form['type'],
        'amount': _form['amount'],
        'currency': _form['currency'],
        'contact': (_form['resource'] as Map?)?['id'] ?? widget.debt['contact'],
        'due': _form['date'],
        'description': _form['description'],
      });
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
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

  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: _form['type'] == 'claim' ? 'آیا نسبت به حذف طلب اطمینان دارین؟' : 'آیا نسبت به حذف بدهی اطمینان دارین؟',
      hint: 'در صورت تایید برای همیشه حذف خواهد شد.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleteLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(debtProvider.notifier).deleteDebt(widget.debt);
      if (mounted) setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } finally {
      if (mounted) {
        setState(() {
          _deleteLoading = false;
          _isDeleteComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => DebtFormPage(
        debt: _form,
        onChanged: (f) => setState(() => _form = f),
        isEditing: true,
        onSave: _handleEditDebt,
        onClose: () => Navigator.of(context).pop(),
        onDelete: _confirmDelete,
        buttonLoading: _buttonLoading,
        isLoadingComplete: _isLoadingComplete,
        deleteLoading: _deleteLoading,
        isDeleteComplete: _isDeleteComplete,
      );
}
