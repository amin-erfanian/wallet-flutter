// Port of views/add-transaction/add-transaction-view.vue: the add form
// ([TransactionForm] = add-transaction/main.component.vue) in a full, square
// sheet (no handle, no swipe). The state and the Vue watchers of both files
// live in [AddTransactionController]; this saves it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_button.dart';
import '../../components/general/loading_circle_tick.dart';
import '../../composables/use_main_currency.dart';
import '../../router/transitions.dart';
import '../../stores/resource/resource_notifier.dart';
import '../../stores/shared/shared_notifier.dart';
import '../../stores/transaction/transaction_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../plugins/toast/toast.dart';
import '../../utilities/error_reporter.dart';
import 'add_transaction_controller.dart';
import 'transaction_form.dart';

/// The `add-transaction` sheet route; `extra` may carry a prefill.
BottomSheetPage<Map<String, dynamic>> addTransactionSheetPage(GoRouterState state) =>
    BottomSheetPage<Map<String, dynamic>>(
      key: state.pageKey,
      name: state.name,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      child: AddTransactionView(prefill: state.extra is Map ? Map<String, dynamic>.from(state.extra! as Map) : null),
    );

/// Called with what was sent to the store and the saved transaction (with its
/// id), so the caller can link to it (`emit('transaction:added', snapshot, saved)`).
typedef TransactionAddedCallback = void Function(Map<String, dynamic> snapshot, Map<String, dynamic>? saved);

/// Opens the form; completes with the saved transaction (`transaction:added`),
/// or null when it was closed.
Future<Map<String, dynamic>?> showAddTransaction(
  BuildContext context, {
  Map<String, dynamic>? prefill,
  String? forceCurrency,
  TransactionAddedCallback? onTransactionAdded,
}) {
  return showPoolatoSheet<Map<String, dynamic>>(
    context,
    size: const SheetSize.full(),
    isRounded: false,
    hasHandle: false,
    swipeToDismiss: false,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => AddTransactionView(
      prefill: prefill,
      forceCurrency: forceCurrency,
      onTransactionAdded: onTransactionAdded,
    ),
  );
}

class AddTransactionView extends ConsumerStatefulWidget {
  const AddTransactionView({super.key, this.prefill, this.forceCurrency, this.onTransactionAdded});

  /// e.g. an SMS draft or settling a debt ({settlement: {amount, currency}}).
  final Map<String, dynamic>? prefill;

  /// Only wallets in this currency can be used, e.g. an installment's
  /// transaction in its loan's currency. null allows any.
  final String? forceCurrency;

  final TransactionAddedCallback? onTransactionAdded;

  @override
  ConsumerState<AddTransactionView> createState() => _AddTransactionViewState();
}

class _AddTransactionViewState extends ConsumerState<AddTransactionView> {
  late final AddTransactionController _controller = AddTransactionController(
    _readDefaults(),
    prefill: widget.prefill,
    forceCurrency: widget.forceCurrency,
  );

  AddTransactionDefaults _readDefaults() => AddTransactionDefaults(
        selectedResource: ref.read(selectedResourceProvider),
        defaultResource: ref.read(defaultResourceProvider),
        defaultExpenseCategory: ref.read(defaultExpenseCategoryProvider),
        defaultIncomeCategory: ref.read(defaultIncomeCategoryProvider),
        commissionType: ref.read(sharedProvider).commissionType,
        mainCurrency: ref.read(mainCurrencyProvider),
      );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_rebuild);
    _controller.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  Future<void> _save() async {
    final controller = _controller;
    if (controller.buttonLoading) return;
    final currencyError = controller.currencyError;
    if (currencyError.isNotEmpty) {
      toast.error(currencyError);
      return;
    }
    final purchase = controller.creditPurchaseFields();
    if (purchase?.error != null) {
      toast.error(purchase!.error!);
      return;
    }
    controller.setLoading(loading: true);
    final payload = {...controller.buildPayload(), ...?purchase?.fields};
    final snapshot = {...payload};
    final store = ref.read(transactionProvider.notifier);
    final navigator = Navigator.of(context);
    try {
      // the saved transaction (with its id) goes along, so the caller can
      // link to it
      final saved = purchase != null
          ? await store.addCreditPurchase(payload, purchase.source)
          : controller.type == 'transfer'
              ? await store.makeTransfer(payload)
              : await store.addTransaction(payload);
      widget.onTransactionAdded?.call(snapshot, saved);
      controller.setLoading(complete: true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop(snapshot);
    } catch (error, stack) {
      // the store has shown what went wrong
      reportError(error, stackTrace: stack, context: {'where': 'Error saving transaction'});
      debugPrint('Error saving transaction: $error');
    } finally {
      if (mounted) controller.setLoading(loading: false, complete: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // useSharedStore / useResourceStore refs: the watchers on them
    void defaultsChanged() => _controller.updateDefaults(_readDefaults());
    ref.listen(defaultResourceProvider, (_, _) => defaultsChanged());
    ref.listen(defaultExpenseCategoryProvider, (_, _) => defaultsChanged());
    ref.listen(defaultIncomeCategoryProvider, (_, _) => defaultsChanged());
    ref.listen(sharedProvider, (_, _) => defaultsChanged());
    ref.listen(mainCurrencyProvider, (_, _) => defaultsChanged());

    final c = _controller;
    return TransactionForm(
      model: c,
      title: 'افزودن تراکنش',
      onClose: _close,
      actions: BaseButton(
        key: const ValueKey('add-transaction-submit'),
        isBlock: true,
        isLoading: c.buttonLoading,
        disabled: !c.canSave,
        prependIcon: 'add',
        loading: LoadingCircleTick(isLoadingComplete: c.isLoadingComplete),
        onPressed: _save,
        child: const Text('افزودن تراکنش'),
      ),
    );
  }
}
