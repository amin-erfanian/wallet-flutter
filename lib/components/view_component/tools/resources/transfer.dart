// Port of components/view-component/tools/resources/transfer.vue (جیب به جیب)
// and edit-transfer.vue (انتقال): the two are the same 95% sheet, the edit
// one starting from a saved transfer, with a delete button.
// A primary header with the amount (a hidden input over the big number:
// tapping it clears the amount) and the source's currency; rows for the
// source and destination (each opens resource-selection sliding in over
// the sheet), the date (expands to the date picker), the commission (card
// to card) and a note.
// Vue quirks kept: the edit sheet shows a saved amount as stored (no commas)
// until it's typed again; the add sheet's date is the one of when it was
// first built; edit/delete errors are only logged.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../stores/resource/resource_notifier.dart';
import '../../../../stores/shared/shared_notifier.dart';
import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/error_reporter.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../../utilities/transfer_fee_utilities.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_expansion.dart';
import '../../../common/base/base_icon.dart';
import '../../../common/base/base_text_input.dart';
import '../../../general/date_picker.dart';
import '../../../general/loading_circle_tick.dart';
import '../../add_transaction/resource_selection.dart';

/// جیب به جیب.
Future<void> showTransfer(BuildContext context) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.percent(95),
      builder: (_) => const TransferSheet(),
    );

/// The edit-transfer sheet for a saved (populated) transfer.
Future<void> showEditTransfer(BuildContext context, Map<String, dynamic> transfer) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.percent(95),
      builder: (_) => TransferSheet(transfer: transfer),
    );

const Color _white = Color(0xFFFAFAFA);
const Curve _slideCurve = Cubic(0.54, 0.35, 0.29, 0.99);

class TransferSheet extends ConsumerStatefulWidget {
  const TransferSheet({super.key, this.transfer});

  /// Edit mode: the transfer being edited.
  final Map<String, dynamic>? transfer;

  @override
  ConsumerState<TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends ConsumerState<TransferSheet> {
  bool get _isEditing => widget.transfer != null;

  late final Map<String, dynamic> _model = _isEditing
      ? {...widget.transfer!}
      : {
          'type': 'transfer',
          'resource': ref.read(defaultResourceProvider),
          'destination': null,
          'category': 'transfer',
          'amount': '',
          'date': getCurrentJalaaliDateTime(),
          'description': '',
          'remainingResourceBalance': null,
          'hasCommission': false,
          'commissionAmount': '',
        };

  final _amountController = TextEditingController();
  final _commissionController = TextEditingController();

  // 'main', 'resource' or 'destination'
  String _currentPage = 'main';
  bool _isDateExpanded = false;
  bool _submitLoading = false;
  bool _removeLoading = false;
  bool _isLoadingComplete = false;

  Map<String, dynamic>? get _resource =>
      _model['resource'] is Map ? Map<String, dynamic>.from(_model['resource'] as Map) : null;
  Map<String, dynamic>? get _destination =>
      _model['destination'] is Map ? Map<String, dynamic>.from(_model['destination'] as Map) : null;
  String get _amount => '${_model['amount'] ?? ''}';
  bool get _hasCommission => jsTruthy(_model['hasCommission']);
  String get _commission => '${_model['commissionAmount'] ?? ''}';

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _commissionController.dispose();
    super.dispose();
  }

  // the inputs show the model: a rejected value is put back
  void _syncControllers() {
    void sync(TextEditingController c, String text) {
      if (c.text != text) c.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    }

    sync(_amountController, formatNumberWithCommas(_amount));
    sync(_commissionController, formatNumberWithCommas(_commission));
  }

  void _update(VoidCallback change) {
    setState(change);
    _syncControllers();
  }

  static final RegExp _allowed = RegExp(r'^(?!0)[0-9]*$');
  static String? _accept(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    return _allowed.hasMatch(value) && value.length <= 12 ? formatNumberWithCommas(value) : null;
  }

  // the card fee of the amount, in the source's currency
  String? _defaultCommission(String amount) {
    final value = jsNumber(removeCommas(amount));
    if (!(value > 0)) return null;
    final fee = calculateTransferFee('card', value, '${_resource?['currency'] ?? 'تومان'}');
    return fee > 0 ? formatNumberWithCommas('$fee') : null;
  }

  void _inputAmount(String raw) => _update(() {
        final value = _accept(raw);
        if (value == null || value == _amount) return;
        _model['amount'] = value;
        if (value.isEmpty) {
          // add: always cleared; edit: only with a commission
          if (!_isEditing || _hasCommission) _model['commissionAmount'] = '';
          return;
        }
        // add recalculates; edit only fills an empty one
        if (_hasCommission && (!_isEditing || _commission.isEmpty)) {
          final fee = _defaultCommission(value);
          if (fee != null) _model['commissionAmount'] = fee;
        }
      });

  void _clearAmount() => _inputAmount('');

  void _setHasCommission(bool value) => _update(() {
        _model['hasCommission'] = value;
        if (value && _commission.isEmpty) {
          final fee = _defaultCommission(_amount);
          if (fee != null) _model['commissionAmount'] = fee;
        }
      });

  void _inputCommission(String raw) => _update(() {
        final value = _accept(raw);
        if (value != null) _model['commissionAmount'] = value;
      });

  void _changePageTo(String page) => setState(() {
        _isDateExpanded = false;
        _currentPage = page;
      });

  void _close() => Navigator.of(context).pop();

  Future<void> _submit() async {
    if (_submitLoading) return;
    setState(() => _submitLoading = true);
    final store = ref.read(transactionProvider.notifier);
    final navigator = Navigator.of(context);
    try {
      if (_isEditing) {
        await store.editTransfer({..._model}, widget.transfer);
        await ref.read(resourceProvider.notifier).getResourceList();
      } else {
        await store.makeTransfer({..._model});
      }
      setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error, stack) {
      if (!_isEditing) reportError(error, stackTrace: stack, context: {'where': 'Error making transfer'});
      debugPrint('${_isEditing ? '' : 'Error making transfer: '}$error');
    } finally {
      if (mounted) {
        setState(() {
          _submitLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    if (_removeLoading) return;
    setState(() => _removeLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(transactionProvider.notifier).deleteTransfer({..._model});
      setState(() => _isLoadingComplete = true);
      await ref.read(resourceProvider.notifier).getResourceList();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _removeLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final page = _currentPage;
    return Stack(
      children: [
        Positioned.fill(child: _main(p)),
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            switchInCurve: _slideCurve,
            switchOutCurve: _slideCurve,
            transitionBuilder: (child, animation) => SlideTransition(
              position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(animation),
              child: child,
            ),
            child: page == 'main'
                ? const SizedBox.shrink(key: ValueKey('main'))
                : ResourceSelection(
                    key: ValueKey(page),
                    onBack: () => _changePageTo('main'),
                    onSelect: (item) {
                      _changePageTo('main');
                      setState(() => _model[page == 'resource' ? 'resource' : 'destination'] = item);
                    },
                    onManage: _close,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _main(PoolatoColors p) {
    final rowStyle = PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10);
    Widget row(Widget child, {VoidCallback? onTap, Key? key}) => GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.all(space(5)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
            child: DefaultTextStyle.merge(style: TextStyle(color: p.textOnMain10, fontFamily: kFontFamily), child: child),
          ),
        );

    Widget labelled(String label, String value) => Row(
          children: [
            Text(label),
            SizedBox(width: space(4)),
            Expanded(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: rowStyle)),
          ],
        );

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          _header(p),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      row(labelled('از:', '${_resource?['name'] ?? ''}'),
                          key: const ValueKey('transfer-resource'), onTap: () => _changePageTo('resource')),
                      row(labelled('به:', '${_destination?['name'] ?? ''}'),
                          key: const ValueKey('transfer-destination'), onTap: () => _changePageTo('destination')),
                      BaseExpansion(
                        expanded: _isDateExpanded,
                        onChanged: (v) => setState(() => _isDateExpanded = v),
                        header: row(labelled('تاریخ:', '${_model['date']}'), key: const ValueKey('transfer-date')),
                        contentBelow: row(DatePicker(
                          value: '${_model['date']}',
                          onChanged: (v) => setState(() => _model['date'] = v),
                        )),
                      ),
                      row(
                        key: const ValueKey('transfer-has-commission'),
                        onTap: () => _setHasCommission(!_hasCommission),
                        Row(
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: Checkbox(
                                value: _hasCommission,
                                onChanged: (v) => _setHasCommission(v ?? false),
                                activeColor: p.primary,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            SizedBox(width: space(2)),
                            Text('کارمزد دارد', style: rowStyle),
                            SizedBox(width: space(2)),
                            Text('(کارت به کارت)', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                          ],
                        ),
                      ),
                      if (_hasCommission)
                        row(
                          Row(
                            children: [
                              const Text('مبلغ کارمزد:'),
                              SizedBox(width: space(1)),
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('transfer-commission'),
                                  controller: _commissionController,
                                  onChanged: _inputCommission,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  style: rowStyle,
                                  cursorColor: p.primary,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    isCollapsed: true,
                                    border: InputBorder.none,
                                    hintText: 'مبلغ کارمزد',
                                    hintStyle: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
                                  ),
                                ),
                              ),
                              SizedBox(width: space(3)),
                              Text('${_resource?['currency'] ?? ''}', style: TextStyle(fontSize: 14, color: p.textOnMain10)),
                            ],
                          ),
                        ),
                      row(
                        Row(
                          children: [
                            const Text('یادداشت:'),
                            SizedBox(width: space(4)),
                            Expanded(
                              child: BaseTextInput(
                                key: const ValueKey('transfer-description'),
                                value: '${_model['description'] ?? ''}',
                                placeholder: 'یادداشت را وارد نمایید',
                                onChanged: (v) => setState(() => _model['description'] = v),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    children: [
                      const Spacer(),
                      Padding(
                        padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
                        child: Row(
                          children: [
                            Expanded(
                              child: BaseButton(
                                key: const ValueKey('transfer-submit'),
                                isBlock: true,
                                isLoading: _submitLoading,
                                loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                                onPressed: _submit,
                                child: Text(_isEditing ? 'ویرایش تراکنش' : 'انتقال'),
                              ),
                            ),
                            if (_isEditing) ...[
                              SizedBox(width: space(4)),
                              GestureDetector(
                                key: const ValueKey('transfer-delete'),
                                onTap: _delete,
                                child: Container(
                                  width: 56,
                                  height: 56,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                                  child: _removeLoading
                                      ? LoadingCircleTick(isLoadingComplete: _isLoadingComplete, color: Colors.white)
                                      : const BaseIcon('trash-bin', size: 24, color: Colors.white),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(PoolatoColors p) {
    // `transfer.amount || '0'`, as stored (an edited transfer's number has no commas)
    final shown = jsTruthy(_model['amount']) ? '${_model['amount']}' : '0';
    return Container(
      color: p.primary,
      padding: EdgeInsets.symmetric(horizontal: space(6), vertical: space(2)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_isEditing ? 'انتقال' : 'جیب به جیب',
                    style: PoolatoTypography.titleSmall.copyWith(color: Colors.white)),
              ),
              Semantics(
                button: true,
                label: 'بستن',
                child: GestureDetector(
                  key: const ValueKey('transfer-close'),
                  onTap: _close,
                  child: const BaseIcon('close-circle', size: 26, color: Colors.white),
                ),
              ),
            ],
          ),
          SizedBox(height: space(4)),
          Row(
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space(2)),
                    child: Stack(
                      alignment: AlignmentDirectional.centerStart,
                      children: [
                        Text(
                          shown,
                          style: const TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 34,
                            letterSpacing: 2,
                            color: Colors.white,
                          ),
                        ),
                        // the hidden input over the number; a tap clears the amount
                        Positioned.fill(
                          child: Opacity(
                            opacity: 0,
                            child: TextField(
                              key: const ValueKey('transfer-amount'),
                              controller: _amountController,
                              autofocus: true,
                              onTap: _clearAmount,
                              onChanged: _inputAmount,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [LengthLimitingTextInputFormatter(20)],
                              showCursor: false,
                              style: const TextStyle(fontSize: 34, letterSpacing: 4),
                              decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: space(3), vertical: space(2)),
                decoration: BoxDecoration(
                  color: const Color(0x33F0F8FF),
                  borderRadius: BorderRadius.circular(Radii.r3x),
                ),
                child: Text('${_resource?['currency'] ?? ''}',
                    style: const TextStyle(fontFamily: kFontFamily, fontSize: 18, color: _white)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
