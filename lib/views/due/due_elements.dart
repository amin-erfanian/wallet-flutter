// Port of views/due/due-elements.vue: a day's events on one card, one compact
// row each: what it is (its loan's icon, the check's bank, the contact, the
// note), a title, a coloured tag naming the kind of event with a short
// detail, and its amount or status.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/view_component/tools/loan/installment_sheet.dart';
import '../../composables/use_main_currency.dart';
import '../../constants/check.dart';
import '../../constants/note.dart';
import '../../index_db/transactions.dart' show idbGetTransactionById;
import '../../router/config/route_names.dart';
import '../../stores/check/check_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/bank_logo_utilities.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/js_values.dart';
import '../../utilities/number_to_persian_ordinal.dart';
import '../tools/check/check_card.dart' show checkBankOf;
import '../tools/check/check_status_sheet.dart';
import '../tools/notes/note_form_sheet.dart';

// the same colors as each tool's tile
const Color _installmentColor = Color(0xFF53C5D5);
const Color _dueColor = Color(0xFFFF8A65);
const Color _checkColor = Color(0xFFF06292);
const Color _noteColor = Color(0xFFA1887F);

class DueElements extends ConsumerWidget {
  const DueElements({
    super.key,
    this.installments = const [],
    this.debts = const [],
    this.debtDues = const [],
    this.checks = const [],
    this.notes = const [],
  });

  final List<Rec> installments;
  final List<Rec> debts;
  final List<Rec> debtDues;
  final List<Rec> checks;
  final List<Rec> notes;

  void _openContact(BuildContext context, Object? contactId) {
    if (!jsTruthy(contactId)) return;
    context.pushNamed(RouteNames.debtContact, pathParameters: {'id': '$contactId'});
  }

  // a deleted transaction counts as none, like on the check's page
  Future<bool> _hasRecordedTransaction(Rec check) async {
    if (!CHECK_TRANSACTION_STATUSES.contains(check['status'])) return false;
    if (!jsTruthy(check['transactionId'])) return false;
    try {
      final stored = await idbGetTransactionById('${check['transactionId']}');
      return stored != null && stored['isDeleted'] != true;
    } catch (error) {
      debugPrint('$error');
      return false;
    }
  }

  // the status, changed as on the check's page: leaving deposited /
  // collected deletes the check's recorded transaction, so that's asked first
  Future<void> _changeCheckStatus(BuildContext context, WidgetRef ref, Rec check) async {
    final store = ref.read(checkProvider.notifier);
    final status = await showCheckStatusSheet(context, selected: check['status']);
    if (status == null || status == check['status']) return;
    Future<void> apply() async {
      try {
        await store.editCheck({...check, 'status': status});
      } catch (error) {
        debugPrint('$error');
      }
    }

    if (!CHECK_TRANSACTION_STATUSES.contains(status) && await _hasRecordedTransaction(check)) {
      if (context.mounted) await confirmCheckStatusChange(context, onConfirm: apply);
    } else {
      await apply();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);

    final rows = [
      for (final installment in installments) _installment(context, p, main, installment),
      for (final debt in debts)
        if (jsTruthy(debt['contact'])) _debt(context, p, main, debt),
      for (final due in debtDues)
        if (jsTruthy(due['contact'])) _debtDue(context, p, main, due),
      for (final check in checks) _check(context, ref, p, main, check),
      for (final note in notes) _note(context, p, note),
    ];

    return Container(
      padding: EdgeInsets.symmetric(horizontal: space(3.5)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r3x)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, row) in rows.indexed)
            index == 0
                ? row
                : DecoratedBox(
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: p['surface-outline-variant']))),
                    child: row,
                  ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- the rows

  // opens its sheet, to pay it or see its transaction
  Widget _installment(BuildContext context, PoolatoColors p, MainCurrency main, Rec installment) {
    final number = installment['currentPayment'];
    final isPaid = jsTruthy(number) && (installment['paidPayments'] as List? ?? const []).contains(number);
    return _row(
      p,
      key: ValueKey('due-installment-${installment['loanId']}-$number'),
      onTap: () => showInstallmentSheet(context,
          loanId: installment['loanId'], installmentNumber: jsNumber(number).toInt()),
      avatar: _avatar(p.iconOrPrimary(installment['color']),
          jsTruthy(installment['icon']) ? '${installment['icon']}' : 'miscellaneous'),
      title: '${installment['title'] ?? ''}',
      meta: [
        _tag(p, 'قسط', _installmentColor),
        _detail(p, '${numberToPersianOrdinal((number ?? 0) as Object)} از ${installment['totalPaymentsCount']}'),
      ],
      end: [
        _amount(p, main, installment['amount'], installment['currency']),
        if (isPaid) _done(p, 'پرداخت شد'),
      ],
    );
  }

  // the contact's own icon and color, as on the debts page
  Widget _contactAvatar(PoolatoColors p, Rec item, Color eventColor) => _avatar(
      jsTruthy(item['contactColor']) ? p.icon('${item['contactColor']}') : eventColor,
      jsTruthy(item['contactIcon']) ? '${item['contactIcon']}' : 'user.outline');

  // a debt / claim with a due date (set by older versions)
  Widget _debt(BuildContext context, PoolatoColors p, MainCurrency main, Rec debt) {
    final isDebt = debt['type'] == 'debt';
    final color = isDebt ? p.error : p.success;
    return _row(
      p,
      key: ValueKey('due-debt-${debt['id']}'),
      onTap: () => _openContact(context, debt['contactId']),
      avatar: _contactAvatar(p, debt, color),
      title: '${debt['contact']}',
      meta: [_tag(p, isDebt ? 'بدهی' : 'طلب', color)],
      description: debt['description'],
      end: [
        _amount(p, main, debt['amount'], debt['currency']),
        if (jsTruthy(debt['isPaid'])) _done(p, 'پرداخت شد'),
      ],
    );
  }

  // a contact's due date
  Widget _debtDue(BuildContext context, PoolatoColors p, MainCurrency main, Rec due) {
    // how much is due then, when it was set; one saved before it had a unit
    // is taken as the main currency
    final amount = jsNumber(due['amount']);
    return _row(
      p,
      key: ValueKey('due-contact-${due['id']}'),
      onTap: () => _openContact(context, due['contactId']),
      avatar: _contactAvatar(p, due, _dueColor),
      title: '${due['contact']}',
      meta: [_tag(p, 'سررسید بدهی و طلب', _dueColor)],
      description: due['description'],
      end: [
        if (!amount.isNaN && amount != 0)
          _amount(p, main, amount, jsTruthy(due['currency']) ? due['currency'] : main.mainCurrency?['name'],
              isRounded: true),
      ],
    );
  }

  // opens its page; its status changes from its badge
  Widget _check(BuildContext context, WidgetRef ref, PoolatoColors p, MainCurrency main, Rec check) {
    final bank = checkBankOf(check);
    final logo = getBankLogoIcon(bank);
    final contacts = check['contacts'] as List? ?? const [];
    // its serial number, or else its first counterparty
    final detail = jsTruthy(check['idNumber'])
        ? '${check['idNumber']}'
        : contacts.isEmpty
            ? ''
            : '${(contacts.first as Map)['name'] ?? ''}';
    final statusColor = p.checkBadge('${check['status']}-fg');
    return _row(
      p,
      key: ValueKey('due-check-${check['id']}'),
      onTap: () => context.pushNamed(RouteNames.checkDetail, pathParameters: {'id': '${check['id']}'}),
      avatar: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.surfaceContainerLowest,
          border: Border.all(color: p['surface-outline-variant']),
        ),
        child: logo.isEmpty ? null : BaseIcon(logo, size: 24),
      ),
      title: jsTruthy(bank?['nameFA']) ? '${bank!['nameFA']}' : 'چک',
      meta: [
        _tag(p, 'چک ${checkTypeLabel(check['type'])}', _checkColor),
        if (detail.isNotEmpty) _detail(p, detail),
      ],
      end: [
        _amount(p, main, check['amount'], check['currency'], color: p.checkBadge('${check['type']}-fg')),
        Semantics(
          button: true,
          label: 'تغییر وضعیت چک',
          child: GestureDetector(
            key: ValueKey('due-check-status-${check['id']}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _changeCheckStatus(context, ref, check),
            child: _pill(
              p.checkBadge('${check['status']}-bg'),
              statusColor,
              CHECK_STATUS_MAPPER[check['status']] ?? '',
              trailing: BaseIcon('arrow-down', size: 10, color: statusColor),
            ),
          ),
        ),
      ],
    );
  }

  // opens its sheet; its text can be copied
  Widget _note(BuildContext context, PoolatoColors p, Rec note) {
    final isDone = note['status'] == NOTE_STATUSES['DONE'];
    final priority = '${note['priority'] ?? NOTE_PRIORITIES['NONE']}';
    final color = p.notePriority(priority);
    return _row(
      p,
      key: ValueKey('due-note-${note['id']}'),
      onTap: () => showNoteFormSheet(context, existingNote: {...note}),
      avatar: _avatar(color, 'note.outline'),
      title: '${note['text'] ?? ''}',
      titleLines: 2,
      isDone: isDone,
      meta: [
        _tag(p, 'یادداشت', _noteColor),
        // its priority, in the priority's color like on the notes page
        if (priority.isNotEmpty && priority != NOTE_PRIORITIES['NONE'])
          _pill(
            color.withValues(alpha: 0.16),
            color,
            'اولویت ${NOTE_PRIORITY_MAPPER[priority] ?? ''}',
            leading: BaseIcon('flag', size: 12, color: color),
            weight: FontWeight.w600,
          ),
      ],
      end: [
        Semantics(
          button: true,
          label: 'کپی متن یادداشت',
          child: GestureDetector(
            key: ValueKey('due-note-copy-${note['id']}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => copyNoteText(note['text']),
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(child: BaseIcon('copy', size: 18, color: p.onSurfaceVariant)),
            ),
          ),
        ),
        if (isDone) _done(p, 'انجام شد'),
      ],
    );
  }

  // ------------------------------------------------------------ the parts

  Widget _row(
    PoolatoColors p, {
    required Key key,
    required VoidCallback onTap,
    required Widget avatar,
    required String title,
    required List<Widget> meta,
    required List<Widget> end,
    int titleLines = 1,
    bool isDone = false,
    Object? description,
  }) =>
      GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: EdgeInsets.symmetric(vertical: space(3)),
          child: Row(
            children: [
              avatar,
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: space(1),
                  children: [
                    Text(
                      title,
                      maxLines: titleLines,
                      softWrap: titleLines > 1,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isDone ? p.onSurfaceVariant : p.onSurface,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                        decorationColor: p.onSurfaceVariant,
                      ),
                    ),
                    Row(spacing: space(1.5), children: meta),
                    if (jsTruthy(description))
                      Text('$description', maxLines: 2, overflow: TextOverflow.ellipsis, style: _small(p)),
                  ],
                ),
              ),
              if (end.isNotEmpty) ...[
                SizedBox(width: space(3)),
                Column(crossAxisAlignment: CrossAxisAlignment.end, spacing: space(1), children: end),
              ],
            ],
          ),
        ),
      );

  TextStyle _small(PoolatoColors p) =>
      TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant);

  Widget _avatar(Color color, String icon) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.16)),
        child: BaseIcon(icon, size: 20, color: color),
      );

  Widget _pill(
    Color background,
    Color color,
    String text, {
    Widget? leading,
    Widget? trailing,
    FontWeight weight = FontWeight.w400,
  }) =>
      Container(
        padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(4)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            ?leading,
            Text(
              text,
              softWrap: false,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, fontWeight: weight, color: color),
            ),
            ?trailing,
          ],
        ),
      );

  // names the kind of event, in its color
  Widget _tag(PoolatoColors p, String text, Color color) =>
      _pill(color.withValues(alpha: 0.14), Color.lerp(p.onSurface, color, 0.7)!, text, weight: FontWeight.w600);

  Widget _done(PoolatoColors p, String text) => _pill(p.success.withValues(alpha: 0.14), p.success, text);

  Widget _detail(PoolatoColors p, String text) => Flexible(
        child: Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: _small(p)),
      );

  // a toman amount in rial when rial is the main currency, and back
  Widget _amount(PoolatoColors p, MainCurrency main, Object? amount, Object? currency,
      {Color? color, bool isRounded = false}) {
    final shown = main.toMainUnit(amount, currency);
    Object? value = shown.amount;
    if (isRounded) {
      final n = jsNumber(value);
      value = jsNum(jsRound((n.isNaN ? 0 : n) * 100) / 100);
    }
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: formatNumberWithCommas(value)),
        TextSpan(text: ' ${shown.currency ?? ''}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
      ]),
      softWrap: false,
      style: PoolatoTypography.vTitleSmall.copyWith(color: color ?? p.onSurface),
    );
  }
}
