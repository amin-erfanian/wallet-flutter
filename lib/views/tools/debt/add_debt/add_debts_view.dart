// Port of views/tools/debt/add-debt/add-debts-view.vue: the full-page sheet
// adding a debt or claim ([prefill]: type, resource (the contact), amount,
// date, description, currency, all optional). `due` keeps the day it
// happened, the field's name on the server and in older app versions.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../components/common/base/base_bottom_sheet.dart';
import '../../../../composables/use_main_currency.dart';
import '../../../../stores/debt/debt_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../utilities/error_reporter.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import 'main_component.dart';

Future<void> showAddDebts(BuildContext context, {Map<String, dynamic>? prefill}) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => AddDebtsView(prefill: prefill),
    );

class AddDebtsView extends ConsumerStatefulWidget {
  const AddDebtsView({super.key, this.prefill});

  final Map<String, dynamic>? prefill;

  @override
  ConsumerState<AddDebtsView> createState() => _AddDebtsViewState();
}

class _AddDebtsViewState extends ConsumerState<AddDebtsView> {
  Map<String, dynamic> _buildDefaultDebt() {
    final mainName = ref.read(mainCurrencyProvider).mainCurrency?['name'];
    return {
      'type': 'debt',
      'currency': jsTruthy(mainName) ? mainName : 'تومان',
      // the contact; the user always picks it themselves
      'resource': null,
      'amount': '',
      'date': getCurrentJalaaliDateTime(),
      'description': '',
    };
  }

  late Map<String, dynamic> _debt = () {
    final base = _buildDefaultDebt();
    final prefill = widget.prefill;
    if (prefill == null) return base;
    return {
      ...base,
      'type': prefill['type'] == 'claim' ? 'claim' : base['type'],
      'resource': prefill['resource'] ?? base['resource'],
      'amount': prefill['amount'] != null ? '${prefill['amount']}' : base['amount'],
      'date': jsTruthy(prefill['date']) ? prefill['date'] : base['date'],
      'description': prefill['description'] ?? base['description'],
      'currency': jsTruthy(prefill['currency']) ? prefill['currency'] : base['currency'],
    };
  }();

  bool _buttonLoading = false;
  bool _isLoadingComplete = false;

  Future<void> _saveDebt() async {
    if (_buttonLoading) return;
    setState(() => _buttonLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(debtProvider.notifier).addDebt({
        'type': _debt['type'],
        'amount': _debt['amount'],
        'due': _debt['date'],
        'description': _debt['description'],
        'contact': (_debt['resource'] as Map?)?['id'] ?? '',
        'currency': _debt['currency'],
      });
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error saving debt'});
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
  Widget build(BuildContext context) => DebtFormPage(
        debt: _debt,
        onChanged: (d) => setState(() => _debt = d),
        onSave: _saveDebt,
        onClose: () => Navigator.of(context).pop(),
        buttonLoading: _buttonLoading,
        isLoadingComplete: _isLoadingComplete,
      );
}
