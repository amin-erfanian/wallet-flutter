// Port of views/tools/check/check-detail.vue: a check's own page (route
// check-detail, /tools/check/:id). The header's ⋮ (edit, delete); a card with
// the amount, bank, due date, status (its row opens the status sheet),
// counterparties and description; once deposited or collected, the recorded
// transaction or recording one; and its reminders until it's settled.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/view_component/reminder/reminders_field.dart';
import '../../../components/view_component/transactions/edit_transaction/edit_transaction.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/check.dart';
import '../../../index_db/transactions.dart' show idbGetPopulatedTransaction, idbGetTransactionById;
import '../../../router/config/route_names.dart';
import '../../../stores/check/check_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/reminder_utilities.dart';
import '../../add_transaction/add_transaction_view.dart';
import 'check_card.dart';
import 'check_form_sheet.dart';
import 'check_status_sheet.dart';

class CheckDetailView extends ConsumerStatefulWidget {
  const CheckDetailView({super.key, required this.checkId});

  final String checkId;

  @override
  ConsumerState<CheckDetailView> createState() => _CheckDetailViewState();
}

class _CheckDetailViewState extends ConsumerState<CheckDetailView> {
  Rec? _transaction;
  bool _isTransactionLoading = false;
  bool _isLinkingTransaction = false;

  Rec? get _check => ref.read(checkProvider).checkById(widget.checkId);

  static bool _hasTransactionStatus(Rec? check) => CHECK_TRANSACTION_STATUSES.contains(check?['status']);

  /// The recorded transaction's id, while the status has one.
  static Object? _transactionIdOf(Rec? check) => _hasTransactionStatus(check) ? check!['transactionId'] : null;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      checkProvider.select((s) => _transactionIdOf(s.checkById(widget.checkId))),
      (_, _) => _loadTransaction(),
    );
    _loadTransaction();
  }

  // a deleted transaction counts as none: the user can record it again
  Future<void> _loadTransaction() async {
    final id = _transactionIdOf(_check);
    if (!jsTruthy(id)) {
      if (_transaction != null) setState(() => _transaction = null);
      return;
    }
    _isTransactionLoading = true;
    Rec? loaded;
    try {
      final stored = await idbGetTransactionById('$id');
      if (stored != null && stored['isDeleted'] != true) loaded = await idbGetPopulatedTransaction(stored);
    } catch (error) {
      debugPrint('$error');
    }
    // the check moved on to another transaction meanwhile
    if (!mounted || _transactionIdOf(_check) != id) return;
    setState(() {
      _transaction = loaded;
      _isTransactionLoading = false;
    });
  }

  // back to the checks page, also when the page was opened directly
  void _goBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.goNamed(RouteNames.check);
    }
  }

  // leaving deposited / collected deletes the related transaction: asked first
  Future<void> _openStatusSheet() async {
    final current = _check;
    final status = await showCheckStatusSheet(context, selected: current?['status']);
    final check = _check;
    if (status == null || check == null || !mounted || status == check['status']) return;
    Future<void> apply() async {
      try {
        await ref.read(checkProvider.notifier).editCheck({...check, 'status': status});
      } catch (error) {
        debugPrint('$error');
      }
    }

    if (_transaction != null && !CHECK_TRANSACTION_STATUSES.contains(status)) {
      await confirmCheckStatusChange(context, onConfirm: apply);
    } else {
      await apply();
    }
  }

  Future<void> _openTransaction(Rec check) async {
    await showEditTransaction(context, _transaction!, forceCurrency: '${check['currency']}');
    // edited or deleted there: shown as it is now
    if (mounted) await _loadTransaction();
  }

  // The add-transaction sheet, filled in with the check: received is income,
  // paid is expense, in the check's currency. The user picks the wallet and
  // the category. The amount goes as a settlement in the check's own unit: a
  // rial check shows in toman while toman is the main currency, and follows
  // the wallet picked
  Future<void> _openAddTransaction(Rec check) async {
    final amount = removeCommas(jsNumberToString((check['amount'] ?? '') as Object));
    final parts = [
      'چک ${check['idNumber']}',
      [for (final c in check['contacts'] as List? ?? const []) (c as Map)['name']].join('، '),
    ];
    await showAddTransaction(
      context,
      prefill: {
        'type': check['type'] == 'income' ? 'income' : 'expense',
        'amount': ref.read(mainCurrencyProvider).toMainUnit(amount, check['currency']).amount,
        'settlement': {'amount': amount, 'currency': check['currency']},
        'description': parts.where((part) => part.isNotEmpty).join(' - '),
      },
      forceCurrency: '${check['currency']}',
      onTransactionAdded: (_, saved) => _linkTransaction(check['id'], saved),
    );
  }

  Future<void> _linkTransaction(Object? checkId, Rec? saved) async {
    if (saved == null || !jsTruthy(saved['id'])) return;
    if (mounted) setState(() => _isLinkingTransaction = true);
    try {
      await ref.read(checkProvider.notifier).linkCheckTransaction(checkId, '${saved['id']}');
    } catch (error) {
      // the store shows what went wrong
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _isLinkingTransaction = false);
    }
  }

  Future<void> _openMenu(Rec check) async {
    final p = context.palette;
    final action = await showPoolatoSheet<String>(
      context,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) {
        Widget item(String key, String icon, String text, Color color) => GestureDetector(
              key: ValueKey('check-menu-$key'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(sheetContext).pop(key),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(2)),
                child: Row(
                  children: [
                    BaseIcon(icon, size: 22, color: color),
                    SizedBox(width: space(3)),
                    Text(text, style: PoolatoTypography.bodyLarge.copyWith(color: color)),
                  ],
                ),
              ),
            );
        return Padding(
          padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), space(6)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              item('edit', 'edit', 'ویرایش چک', p.onSurface),
              item('delete', 'trash-bin', 'حذف چک', p.error),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      final result = await showCheckFormSheet(context, existingCheck: {...check});
      if (result == CheckFormResult.deleted && mounted) _goBack();
      return;
    }
    // the page closes after the modal does
    var isDeleted = false;
    await confirmCheckDelete(context, onConfirm: () async {
      await ref.read(checkProvider.notifier).deleteCheck(check);
      isDeleted = true;
    });
    if (isDeleted && mounted) _goBack();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final check = ref.watch(checkProvider.select((s) => s.checkById(widget.checkId)));

    final header = BaseReturnHeader(
      title: jsTruthy(check?['idNumber']) ? 'چک ${check!['idNumber']}' : 'چک',
      onReturn: _goBack,
      appendCorner: check == null
          ? null
          : BaseHeaderButton(
              key: const ValueKey('check-detail-menu'),
              icon: 'dots',
              label: 'گزینه‌های بیشتر: ویرایش، حذف',
              onPressed: () => _openMenu(check),
            ),
    );

    if (check == null) {
      return ColoredBox(
        color: p.surface,
        child: Column(
          children: [
            header,
            Padding(
              padding: EdgeInsets.only(top: space(16)),
              child: Column(
                spacing: space(3),
                children: [
                  Text('این چک پیدا نشد.', style: TextStyle(fontFamily: kFontFamily, color: p.onSurfaceVariant)),
                  BaseButton(variant: ButtonVariant.tonal, onPressed: _goBack, child: const Text('بازگشت')),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final Widget? transactionCard = !_hasTransactionStatus(check)
        ? null
        : _transaction != null
            ? _linkedCard(p, check, _transaction!)
            : _isTransactionLoading
                ? null
                : _askCard(p, check);

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          header,
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(24)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _infoCard(p, check),
                      // deposited or collected: the money moved, so it has a
                      // transaction
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: transactionCard == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                key: ValueKey(_transaction != null),
                                padding: EdgeInsets.only(top: space(3)),
                                child: transactionCard,
                              ),
                      ),
                      // a settled check has nothing left to remind of
                      if (!const ['collected', 'returned', 'bounced'].contains(check['status'])) ...[
                        SizedBox(height: space(3)),
                        RemindersCard(
                          target: {'type': 'check', 'id': check['id']},
                          subtitle: getCheckReminderSubtitle(check),
                          dueDate: '${check['due']}',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(PoolatoColors p, {Key? key, BoxBorder? border, required List<Widget> children}) => Container(
        key: key,
        padding: EdgeInsets.all(space(4)),
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(Radii.r4x),
          border: border,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: space(2), children: children),
      );

  Widget _infoCard(PoolatoColors p, Rec check) {
    final main = ref.watch(mainCurrencyProvider);
    final bank = checkBankOf(check);
    final contacts = check['contacts'] as List? ?? const [];
    final hasDescription = jsTruthy(check['description']);
    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final value = PoolatoTypography.bodyMedium.copyWith(color: p.onSurface);
    final isOverdue = jalaaliDateKey(check['due']) < jalaaliDateKey(getCurrentJalaaliDateTime());
    final statusDate = _hasTransactionStatus(check) && jsTruthy(check['statusChangedAt'])
        ? ' · ${formatJalaaliFullDate('${check['statusChangedAt']}', showDayName: false, showYear: false)}'
        : '';

    BoxDecoration line({bool isLast = false}) => BoxDecoration(
          border: isLast ? null : Border(bottom: BorderSide(color: p['surface-outline-variant'])),
        );
    Widget row(String label, Widget child, {bool isLast = false}) => Container(
          constraints: const BoxConstraints(minHeight: 40),
          decoration: line(isLast: isLast),
          child: Row(
            children: [
              Text(label, style: muted),
              SizedBox(width: space(3)),
              Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: child)),
            ],
          ),
        );

    return _card(p, children: [
      Padding(
        padding: EdgeInsets.only(bottom: space(1)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('مبلغ', style: muted),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: checkAmountInMain(main, check)),
                      TextSpan(
                        text: ' ${main.mainCurrency?['name'] ?? ''}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ]),
                    key: const ValueKey('check-detail-amount'),
                    style: TextStyle(
                        fontFamily: kFontFamily,
                        fontSize: 22,
                        height: 32 / 22,
                        fontWeight: FontWeight.w700,
                        color: p.onSurface),
                  ),
                ],
              ),
            ),
            SizedBox(width: space(3)),
            CheckBadge(colorKey: '${check['type']}', text: checkTypeLabel(check['type'])),
          ],
        ),
      ),
      row('بانک', Text(jsTruthy(bank?['nameFA']) ? '${bank!['nameFA']}' : '-', style: value)),
      row(
        'تاریخ سررسید',
        Text(formatJalaaliFullDate('${check['due']}'), style: isOverdue ? value.copyWith(color: p.error) : value),
      ),
      // the whole row opens the status sheet
      Semantics(
        button: true,
        label: 'تغییر وضعیت چک',
        child: GestureDetector(
          key: const ValueKey('check-detail-status'),
          behavior: HitTestBehavior.opaque,
          onTap: _openStatusSheet,
          child: row(
            'وضعیت چک',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckBadge(
                  colorKey: '${check['status']}',
                  text: '${CHECK_STATUS_MAPPER[check['status']] ?? ''}$statusDate',
                ),
                SizedBox(width: space(1.5)),
                BaseIcon('chevron-left', size: 16, color: p.onSurfaceVariant),
              ],
            ),
            isLast: contacts.isEmpty && !hasDescription,
          ),
        ),
      ),
      if (contacts.isNotEmpty)
        // the label stays on the first line while the chips wrap under it
        Container(
          constraints: const BoxConstraints(minHeight: 40),
          decoration: line(isLast: !hasDescription),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: EdgeInsets.only(top: space(2.5)), child: Text('طرف حساب', style: muted)),
              SizedBox(width: space(3)),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: space(2)),
                  // the same chips as the checks list's cards
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: space(1.5),
                    runSpacing: space(1.5),
                    children: [
                      for (final contact in contacts) CheckContactChip(text: '${(contact as Map)['name'] ?? ''}'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      if (hasDescription)
        Padding(
          padding: EdgeInsets.only(top: space(2)),
          child: Text('${check['description']}', style: muted),
        ),
    ]);
  }

  Widget _receipt({required Color background, required Color color}) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: background),
        child: BaseIcon('receipt', size: 20, color: color),
      );

  Widget _linkedCard(PoolatoColors p, Rec check, Rec transaction) {
    final bold = PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface);
    final category = (transaction['category'] as Map?)?['name'];
    final resource = (transaction['resource'] as Map?)?['name'];
    return _card(p, key: const ValueKey('check-linked'), children: [
      Text('تراکنش مرتبط', style: bold),
      GestureDetector(
        key: const ValueKey('check-transaction'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _openTransaction(check),
        child: Container(
          padding: EdgeInsets.all(space(3)),
          decoration:
              BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(Radii.r3x)),
          child: Row(
            children: [
              _receipt(background: p.surfaceContainer, color: p.onSurfaceVariant),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(jsTruthy(category) ? '$category' : 'تراکنش چک', style: bold),
                    Text(
                      '${jsTruthy(resource) ? resource : 'حساب حذف‌شده'} · '
                      '${formatJalaaliFullDate('${transaction['date']}', showDayName: false)}',
                      style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space(3)),
              Text(
                formatNumberWithCommas(transaction['amount']),
                softWrap: false,
                style: bold.copyWith(
                    color: switch (transaction['type']) { 'income' => p.success, 'expense' => p.error, _ => null }),
              ),
              SizedBox(width: space(3)),
              BaseIcon('chevron-left', size: 18, color: p.onSurfaceVariant),
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _askCard(PoolatoColors p, Rec check) => _card(
        p,
        key: const ValueKey('check-ask'),
        border: Border.all(color: p.primary.withValues(alpha: 0.35)),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _receipt(background: p['primary-container'], color: p['on-primary-container']),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text('تراکنش مرتبط',
                        style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                    Text(
                      '${check['type'] == 'income' ? 'مبلغ این چک به حسابتان واریز شد؟' : 'مبلغ این چک از حسابتان برداشت شد؟'} '
                      'تراکنشش را ثبت کنید تا موجودی کیف پول درست بماند.',
                      style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          BaseButton(
            key: const ValueKey('check-add-transaction'),
            isBlock: true,
            isLoading: _isLinkingTransaction,
            prependIcon: 'add',
            onPressed: () => _openAddTransaction(check),
            child: const Text('افزودن تراکنش مرتبط'),
          ),
        ],
      );
}
