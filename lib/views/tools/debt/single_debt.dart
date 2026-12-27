// Port of views/tools/debt/single-debt.vue: a contact's debts page (route
// debt-contact, /tools/debt/:id). Their balance per currency, each with a
// settle button (with money: the transfer sheet; without: an offsetting
// record), with an approximate total when a currency isn't the main one;
// their settlement due dates (with reminders); pay / receive / record
// buttons; and the history (transfers with them and their debt records)
// under a title per month.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/view_component/tools/debt/debt_due_sheet.dart';
import '../../../components/view_component/tools/debt/debt_settle_sheet.dart';
import '../../../components/view_component/tools/debt/debt_transaction_item.dart';
import '../../../components/view_component/transactions/edit_transaction/edit_transaction.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/jalaali_data.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/contacts/contacts_notifier.dart';
import '../../../stores/debt/debt_notifier.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/contact_balances.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/js_array.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/loan_overview_utilities.dart' show daysFromToday;
import '../../add_transaction/add_transaction_view.dart';
import 'add_debt/add_debts_view.dart';
import 'edit_debt/edit_debt.dart';

typedef _Rec = Map<String, dynamic>;

/// One settlement due date as its row shows it.
typedef _DueRow = ({_Rec raw, int days, String dateText, String relativeText, bool isLate, int reminderCount});

// a jalaali "1405/10/3" (maybe with a time after it) as [1405, 10, 3]
List<int> _parseJalaali(Object? date) =>
    '${date ?? ''}'.split(' ')[0].split('/').map((s) => int.tryParse(s) ?? 0).toList();

// the day as a sortable number, 14051003; 0 when there's no date
int _sortTime(_Rec item) {
  final p = _parseJalaali(item['date']);
  if (p.length < 3 || p[0] == 0 || p[1] == 0 || p[2] == 0) return 0;
  return p[0] * 10000 + p[1] * 100 + p[2];
}

num _createdAtTime(_Rec item) {
  final c = (item['raw'] as Map?)?['createdAt'];
  if (!jsTruthy(c)) return 0;
  final n = jsNumber(c);
  if (n.isFinite) return n;
  return DateTime.tryParse('$c')?.millisecondsSinceEpoch ?? 0;
}

int _sortByDateDesc(_Rec a, _Rec b) {
  final diff = _sortTime(b) - _sortTime(a);
  if (diff != 0) return diff;
  return (_createdAtTime(b) - _createdAtTime(a)).sign.toInt();
}

_Rec _normalizeDebtItem(_Rec debt, int index) => {
      'key': 'debt-${jsTruthy(debt['id']) ? debt['id'] : index}',
      'itemType': 'debt',
      'type': debt['type'],
      'amount': jsTruthy(debt['amount']) ? debt['amount'] : 0,
      'currency': debt['currency'] ?? '',
      'description': debt['description'] ?? '',
      'createdAt': debt['createdAt'] ?? 0,
      'date': debt['due'] ?? '',
      'raw': debt,
    };

_Rec _normalizeTransactionItem(_Rec transaction, int index) => {
      'key': 'transaction-${jsTruthy(transaction['id']) ? transaction['id'] : jsTruthy(transaction['createdAt']) ? transaction['createdAt'] : index}',
      'itemType': 'transaction',
      'type': transaction['type'],
      'amount': jsTruthy(transaction['amount']) ? transaction['amount'] : 0,
      'currency': jsTruthy(transaction['currency'])
          ? transaction['currency']
          : ((transaction['resource'] as Map?)?['currency'] ?? ''),
      'description': transaction['description'] ?? '',
      'createdAt': transaction['createdAt'] ?? 0,
      'date': transaction['date'] ?? '',
      'raw': transaction,
    };

class SingleDebtView extends ConsumerStatefulWidget {
  const SingleDebtView({super.key, required this.contactId});

  final String contactId;

  @override
  ConsumerState<SingleDebtView> createState() => _SingleDebtViewState();
}

class _SingleDebtViewState extends ConsumerState<SingleDebtView> {
  Object? _deletingDue;

  _Rec? get _contact {
    for (final c in ref.read(contactsProvider).contacts) {
      if (c['id'] == widget.contactId && c['isDeleted'] != true) return c;
    }
    return null;
  }

  // a due date's amount as "1,000,000 تومان"; one saved before it had a unit
  // is taken as the main currency
  String _dueAmountText(MainCurrency main, _Rec due) {
    final n = jsNumber(due['amount']);
    final shown = main.toMainUnit(n.isNaN ? 0 : n, jsTruthy(due['currency']) ? due['currency'] : main.mainCurrency?['name']);
    final amount = jsNumber(shown.amount);
    final rounded = jsNum(jsRound((amount.isNaN ? 0 : amount) * 100) / 100);
    return '${formatNumberWithCommas(jsNumberToString(rounded))} ${shown.currency ?? ''}'.trim();
  }

  void _openTransferWithPrefill(_Rec prefill) => showAddTransaction(context, prefill: {'type': 'transfer', ...prefill});

  void _handleDebtClick() {
    final contact = _contact;
    if (contact == null) return;
    _openTransferWithPrefill({'destination': contact});
  }

  void _handleClaimClick() {
    final contact = _contact;
    if (contact == null) return;
    _openTransferWithPrefill({'resource': contact});
  }

  void _handleSettleClick(ConsolidatedBalance item) {
    final contact = _contact;
    if (contact == null || item.amount == 0) return;
    final amount = jsNumberToString(item.amount.abs());
    final isDebt = item.amount < 0;
    // Paying them back: the wallet picked sets the currency. Receiving from
    // them: it's the balance's own currency. Either way only wallets in that
    // currency are offered (see add-transaction-view).
    _openTransferWithPrefill({
      'amount': amount,
      'settlement': {'amount': amount, 'currency': item.currencyName},
      if (isDebt) 'destination': contact else ...{'resource': contact, 'currency': item.currencyName},
    });
  }

  // a debt or claim written down, without money moving
  void _handleRecordClick() {
    final contact = _contact;
    if (contact == null) return;
    showAddDebts(context, prefill: {'resource': contact});
  }

  // asks how a currency's balance was settled first: with money opens the
  // transfer sheet (handleSettleClick), without writes an offsetting record
  Future<void> _openSettleSheet(ConsolidatedBalance item) async {
    final withMoney = await showDebtSettleSheet(context, contact: _contact, item: item);
    if (withMoney != null && mounted) _handleSettleClick(withMoney);
  }

  // null adds a due date; a due edits it
  void _openDueSheet(_Rec? due) => showDebtDueSheet(context, contact: _contact, existingDue: due);

  void _handleDebtItemClick(_Rec item) {
    final raw = Map<String, dynamic>.from(item['raw'] as Map);
    if (item['itemType'] == 'transaction') {
      showEditTransaction(context, raw);
      return;
    }
    showEditDebt(context, raw);
  }

  // the bin on a due's row asks first, then removes the due and all its
  // reminders, like the sheet's delete button
  Future<void> _askDeleteDue(_DueRow due) async {
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'سررسید ${due.dateText} حذف شود؟',
      hint: due.reminderCount > 0
          ? 'این سررسید و همه یادآورهای آن برای همیشه حذف خواهند شد.'
          : 'این سررسید برای همیشه حذف خواهد شد.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    final contact = _contact;
    if (!confirmed || !mounted || contact == null || _deletingDue != null) return;
    setState(() => _deletingDue = due.raw);
    try {
      await ref.read(contactsProvider.notifier).deleteContactDue(contact, due.raw);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _deletingDue = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final groupedDebts = ref.watch(groupedDebtsProvider);
    final transactionList = ref.watch(transactionProvider.select((s) => s.transactionList));
    ref.watch(reminderProvider);
    _Rec? contact;
    for (final c in ref.watch(contactsProvider.select((s) => s.contacts))) {
      if (c['id'] == widget.contactId && c['isDeleted'] != true) {
        contact = c;
        break;
      }
    }

    final header = BaseReturnHeader(
      title: jsTruthy(contact?['name']) ? '${contact!['name']}' : 'مخاطب',
      returnPath: '/tools/debt',
      titleStart: contact == null
          ? null
          : Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(contact['color'] as String?)),
              child: BaseIcon('${contact['icon']}', size: 22, color: const Color(0xFFFAFAFA)),
            ),
    );

    if (contact == null) {
      return ColoredBox(
        color: p.surface,
        child: Column(
          children: [
            header,
            Padding(
              padding: EdgeInsets.only(top: space(16)),
              child: Text('این مخاطب پیدا نشد.', style: TextStyle(fontFamily: kFontFamily, color: p.onSurfaceVariant)),
            ),
          ],
        ),
      );
    }

    final mainCurrencyName = jsTruthy(main.mainCurrency?['name']) ? '${main.mainCurrency!['name']}' : 'تومان';
    final balances = contactConsolidatedBalances(contact, groupedDebts, main,
        debtWord: 'بدهکار', claimWord: 'طلبکار', useMainConversion: true);
    // with another currency than the main one the total is only approximate
    final hasForeignBalance = balances.any((item) => item.currencyName != mainCurrencyName);
    // all of the contact's balances in the main currency, the others at
    // today's rates
    final totalBalance = jsNum(balances.fold<num>(
        0,
        (sum, item) =>
            sum +
            (item.currencyName == mainCurrencyName
                ? item.amount
                : item.amount.sign * main.convertToMainCurrency(item.amount.abs(), item.currencyName))));

    final contactId = contact['id'];
    final items = jsSorted([
      for (final (i, debt) in (groupedDebts[contactId]?.debts ?? const <_Rec>[]).indexed) _normalizeDebtItem(debt, i),
      for (final (i, t) in transactionList
          .where((t) => (t['resource'] as Map?)?['id'] == contactId || (t['destination'] as Map?)?['id'] == contactId)
          .indexed)
        _normalizeTransactionItem(t, i),
    ], _sortByDateDesc);

    // the history under a title per month, newest first: "دی ۱۴۰۵"
    final months = <({String key, String title, List<_Rec> items})>[];
    for (final item in items) {
      final parts = _parseJalaali(item['date']);
      final year = parts.isNotEmpty ? parts[0] : 0;
      final month = parts.length > 1 ? parts[1] : 0;
      final key = year != 0 && month != 0 ? '$year/$month' : 'undated';
      if (months.isEmpty || months.last.key != key) {
        months.add((
          key: key,
          title: key == 'undated'
              ? 'بدون تاریخ'
              : '${month >= 1 && month <= 12 ? JALAALI_MONTH_NAMES[month - 1] : 'undefined'} $year',
          items: [],
        ));
      }
      months.last.items.add(item);
    }

    final contactDues = normalizeDues(contact['dues']);
    // the settlement due dates by date: "۱۰ دی ۱۴۰۵ · ۳ روز گذشته"
    final reminders = ref.read(reminderProvider);
    final sortedDues = jsSorted(<_DueRow>[
      for (final due in contactDues)
        if (jsTruthy(due['date']))
          () {
            final days = daysFromToday('${due['date']}');
            var relativeText = 'امروز';
            if (days < 0) {
              relativeText = '${-days} روز گذشته';
            } else if (days > 0) {
              relativeText = '$days روز دیگر';
            }
            return (
              raw: due,
              days: days,
              dateText: formatJalaaliFullDate('${due['date']}', showDayName: false),
              relativeText: relativeText,
              isLate: days <= 0,
              reminderCount: jsTruthy(due['id']) ? reminders.remindersOf('debt', due['id']).length : 0,
            );
          }(),
    ], (a, b) => a.days - b.days);

    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final cardTitle = PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface);
    BoxDecoration card() => BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4)));
    List<Widget> gapped(List<Widget> children, double gap) => [
          for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: gap), c],
        ];

    Widget balanceRow(ConsolidatedBalance item) {
      final isDebt = item.amount < 0;
      final foreground = isDebt ? p.error : p['on-success-container'];
      return Container(
        key: ValueKey('single-debt-balance-${item.currency}'),
        padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
        decoration: BoxDecoration(
          color: isDebt ? p['error-container'] : p['success-container'],
          borderRadius: BorderRadius.circular(space(3)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${item.statusText} هستی', style: PoolatoTypography.bodySmall.copyWith(color: p['text-on-main-10'])),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${item.amountText} '),
                      TextSpan(text: item.currencyName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                    ]),
                    style: TextStyle(
                        fontFamily: kFontFamily, fontSize: 17, fontWeight: FontWeight.w700, height: 26 / 17, color: foreground),
                  ),
                ],
              ),
            ),
            SizedBox(width: space(2.5)),
            Semantics(
              button: true,
              child: GestureDetector(
                key: ValueKey('single-debt-settle-${item.currency}'),
                onTap: () => _openSettleSheet(item),
                child: Container(
                  height: 32,
                  padding: EdgeInsets.symmetric(horizontal: space(3)),
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
                  child: Text('تسویه',
                      style: TextStyle(
                          fontFamily: kFontFamily, fontSize: 12, fontWeight: FontWeight.w700, color: p.onSurface)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final balanceCard = Container(
      padding: EdgeInsets.all(space(4)),
      decoration: card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: gapped([
          Text('مانده حساب', style: cardTitle),
          if (balances.isEmpty) Text('با هم بی‌حساب هستید.', style: muted),
          for (final item in balances) balanceRow(item),
          if (balances.isNotEmpty && hasForeignBalance) ...[
            Container(
              padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
              // dashed upstream
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p['surface-outline-variant']))),
              child: Row(
                children: [
                  Expanded(child: Text('معادل تقریبی کل', style: muted)),
                  SizedBox(width: space(2)),
                  Text.rich(
                    totalBalance == 0
                        ? const TextSpan(text: 'بی‌حساب')
                        : TextSpan(children: [
                            TextSpan(text: '${formatNumberWithCommas(jsNumberToString(totalBalance.abs()))} '),
                            TextSpan(
                              text: '$mainCurrencyName ${totalBalance > 0 ? 'طلب' : 'بدهی'}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ]),
                    style: TextStyle(
                      fontFamily: kFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: totalBalance > 0
                          ? p['on-success-container']
                          : totalBalance < 0
                              ? p.error
                              : p.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            // the foreign balances are converted at today's rates
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GestureDetector(
                key: const ValueKey('single-debt-rates'),
                onTap: () => context.pushNamed(RouteNames.currency),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: space(1)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BaseIcon('info-circle.outline', size: 14, color: p.onSurfaceVariant),
                      SizedBox(width: space(1)),
                      Text('مشاهده نرخ‌ها',
                          style: TextStyle(
                              fontFamily: kFontFamily,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              height: 16 / 11,
                              color: p.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ], space(2)),
      ),
    );

    Widget pill({required Widget child, Color? background}) => Container(
          height: 22,
          padding: EdgeInsets.symmetric(horizontal: space(2)),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
          child: child,
        );

    Widget dueRow(_DueRow due) {
      final raw = due.raw;
      final lateColor = due.isLate ? p.error : null;
      final dueAmount = jsNumber(raw['amount']);
      final isDeleting = identical(_deletingDue, raw);
      return Semantics(
        button: true,
        child: GestureDetector(
          key: ValueKey('single-debt-due-${raw['id'] ?? raw['date']}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _openDueSheet(raw),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
            decoration: BoxDecoration(color: p.surfaceContainerLow, borderRadius: BorderRadius.circular(space(3))),
            child: Row(
              children: [
                BaseIcon('calendar.outline', size: 20, color: lateColor ?? p.onSurface),
                SizedBox(width: space(2.5)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '${due.dateText} '),
                          TextSpan(text: '· ${due.relativeText}', style: const TextStyle(fontSize: 11)),
                        ]),
                        style: PoolatoTypography.bodyMedium
                            .copyWith(fontWeight: FontWeight.w500, color: lateColor ?? p.onSurface),
                      ),
                      // how much is due then, in the main currency
                      if (!dueAmount.isNaN && dueAmount != 0)
                        Text(_dueAmountText(main, raw),
                            softWrap: false,
                            style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w600, color: p.onSurface)),
                      if (jsTruthy(raw['description']))
                        Text('${raw['description']}',
                            maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: muted),
                    ],
                  ),
                ),
                SizedBox(width: space(2.5)),
                Semantics(
                  button: true,
                  label: 'حذف سررسید ${due.dateText}',
                  child: GestureDetector(
                    key: ValueKey('single-debt-due-delete-${raw['id'] ?? raw['date']}'),
                    onTap: isDeleting ? null : () => _askDeleteDue(due),
                    child: Opacity(
                      opacity: isDeleting ? 0.4 : 1,
                      child: pill(
                        background: p.surfaceContainer,
                        child: BaseIcon('trash-bin', size: 12, color: p['text-on-main-10']),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: space(2.5)),
                pill(
                  background: due.reminderCount > 0 ? p.surfaceContainer : Colors.transparent,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BaseIcon('notification.outline',
                          size: 12, color: due.reminderCount > 0 ? p['text-on-main-10'] : p.onSurfaceVariant),
                      const SizedBox(width: 3),
                      Text(due.reminderCount > 0 ? '${due.reminderCount}' : 'بدون یادآور',
                          style: TextStyle(
                              fontFamily: kFontFamily,
                              fontSize: 11,
                              color: due.reminderCount > 0 ? p['text-on-main-10'] : p.onSurfaceVariant)),
                    ],
                  ),
                ),
                SizedBox(width: space(2.5)),
                BaseIcon('chevron-left', size: 16, color: p.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
    }

    final dueCard = Container(
      padding: EdgeInsets.all(space(4)),
      decoration: card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: gapped([
          Row(
            children: [
              Expanded(child: Text('سررسیدهای تسویه', style: cardTitle)),
              GestureDetector(
                key: const ValueKey('single-debt-add-due'),
                onTap: () => _openDueSheet(null),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BaseIcon('add', size: 16, color: p.primary),
                    SizedBox(width: space(1)),
                    Text('افزودن', style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.primary)),
                  ],
                ),
              ),
            ],
          ),
          for (final due in sortedDues) dueRow(due),
          if (contactDues.isEmpty) Text('تاریخی برای تسویه ثبت نشده.', style: muted),
        ], space(2)),
      ),
    );

    Widget action(String key, Widget icon, String title, String hint, VoidCallback onTap) => Expanded(
          child: Semantics(
            button: true,
            child: GestureDetector(
              key: ValueKey(key),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(1)),
                decoration:
                    BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(space(3))),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon,
                    SizedBox(height: space(1)),
                    Text(title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 18 / 12,
                            color: p.onSurface)),
                    SizedBox(height: space(1)),
                    Text(hint,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontFamily: kFontFamily, fontSize: 10, height: 14 / 10, color: p.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
          ),
        );

    final actions = Container(
      padding: EdgeInsets.all(space(3)),
      decoration: card(),
      // the tallest action's height for all three
      child: IntrinsicHeight(child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          action('single-debt-pay', RotatedBox(quarterTurns: 2, child: BaseIcon('arrow-down', size: 18, color: p.error)),
              'پرداخت', 'پول دادم', _handleDebtClick),
          SizedBox(width: space(2)),
          action('single-debt-receive', BaseIcon('arrow-down', size: 18, color: p.success), 'دریافت', 'پول گرفتم',
              _handleClaimClick),
          SizedBox(width: space(2)),
          action('single-debt-record', BaseIcon('note.outline', size: 18, color: p.onSurfaceVariant), 'بدهی / طلب',
              'بدون انتقال پول', _handleRecordClick),
        ],
      )),
    );

    final history = months.isEmpty
        ? [
            Container(
              padding: EdgeInsets.all(space(4)),
              decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r3x)),
              child: Text('هیچ تراکنش بدهی و طلبی برای این مخاطب ندارین',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 13, color: p['text-on-main-30'])),
            ),
          ]
        : [
            for (final month in months) ...[
              Padding(
                key: ValueKey('single-debt-month-${month.key}'),
                padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
                child: Text(month.title, style: cardTitle),
              ),
              for (final item in month.items)
                DebtTransactionItem(
                  key: ValueKey(item['key']),
                  item: item,
                  contact: contact,
                  onTap: () => _handleDebtItemClick(item),
                ),
            ],
          ];

    // the header stays put; only the content under it scrolls
    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          header,
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: SingleChildScrollView(
                key: const ValueKey('single-debt-main'),
                padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(8)),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kMaxWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: gapped([
                        balanceCard,
                        if (balances.isNotEmpty || contactDues.isNotEmpty) dueCard,
                        actions,
                        ...history,
                      ], space(3)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
