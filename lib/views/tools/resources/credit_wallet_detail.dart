// Port of views/tools/resources/credit-wallet-detail.vue: a credit wallet's
// own page (route credit-wallet-detail, /tools/resources/credit/:id): what's
// left of its credits, the next bill (paid with a transfer into the wallet)
// and the later ones, the installment purchases, its payment reminders, its
// terms, then its transactions. While it's open, adding a transaction starts
// with this wallet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/options.dart';
import '../../../components/shared/titled_transaction_list.dart';
import '../../../components/view_component/reminder/reminders_field.dart';
import '../../../components/view_component/tools/credit/credit_bill_card.dart';
import '../../../components/view_component/tools/credit/credit_meters.dart';
import '../../../components/view_component/tools/credit/credit_purchase_card.dart';
import '../../../components/view_component/tools/credit/credit_wallets_list.dart' show creditsLeftOf;
import '../../../components/view_component/transactions/edit_transaction/edit_transaction.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/credit_wallets.dart';
import '../../../constants/reminder.dart';
import '../../../layout/page_layout.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../stores/shared/shared_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/credit_bill_utilities.dart';
import '../../../utilities/credit_wallet_utilities.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../add_resource/add_credit_resource.dart';
import '../../add_transaction/add_transaction_view.dart';

/// Opens a credit wallet's page (`router.push({ name: 'credit-wallet-detail' })`).
void openCreditWalletDetail(BuildContext context, Object? id) =>
    context.pushNamed(RouteNames.creditWalletDetail, pathParameters: {'id': '$id'});

class CreditWalletDetailView extends ConsumerStatefulWidget {
  const CreditWalletDetailView({super.key, required this.walletId});

  final String walletId;

  @override
  ConsumerState<CreditWalletDetailView> createState() => _CreditWalletDetailViewState();
}

class _CreditWalletDetailViewState extends ConsumerState<CreditWalletDetailView> {
  // read once: dispose() must not use ref
  late final ResourceNotifier _resourceStore;
  bool _showSettled = false;

  @override
  void initState() {
    super.initState();
    _resourceStore = ref.read(resourceProvider.notifier);
    _selectWallet();
  }

  @override
  void didUpdateWidget(CreditWalletDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.walletId != widget.walletId) _selectWallet();
  }

  // while it's open, adding a transaction starts with this wallet
  void _selectWallet() => Future.microtask(() {
        if (mounted) _resourceStore.selectResourceById(widget.walletId);
      });

  @override
  void dispose() {
    final store = _resourceStore;
    Future.microtask(() => store.selectResourceById(''));
    super.dispose();
  }

  // back to the wallets, also when the page was opened directly
  void _goBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.goNamed(RouteNames.resources);
    }
  }

  // paying the bill is a transfer from another wallet of the same unit
  Future<void> _openPayment(Map<String, dynamic> wallet, CreditBill bill) async {
    final currency = wallet['currency'];
    bool isUsable(Map<String, dynamic>? r) => r != null && r['currency'] == currency;
    final defaultResource = ref.read(defaultResourceProvider);
    await showAddTransaction(context, prefill: {
      'type': 'transfer',
      'resource':
          isUsable(defaultResource) ? defaultResource : ref.read(sortedResourcesProvider).where(isUsable).firstOrNull,
      'destination': wallet,
      'amount': ref.read(mainCurrencyProvider).toMainUnit(bill.remaining, currency).amount,
      'description': 'پرداخت ${wallet['name']}',
    });
  }

  void _openPurchase(Object? id) {
    final transaction =
        ref.read(transactionProvider).transactionList.where((t) => t['id'] == id).firstOrNull;
    if (transaction != null) showEditTransaction(context, {...transaction});
  }

  Future<void> _handleMenuAction(String key, Map<String, dynamic> wallet) async {
    if (key == 'edit') {
      await showAddCreditResource(context, existingResource: wallet);
      return;
    }
    final isConfirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف کیف اعتباری اطمینان دارین؟',
      hint: 'کیف اعتباری، قبض‌ها و یادآورهایش حذف می‌شوند. تراکنش‌ها در لیست تراکنش‌ها می‌مانند.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (!isConfirmed) return;
    await _resourceStore.deleteResource(wallet);
    if (mounted) _goBack();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final id = widget.walletId;
    final wallet = ref.watch(creditWalletsProvider).where((r) => '${r['id']}' == id).firstOrNull;
    final statement = wallet == null ? null : ref.watch(creditStatementsProvider)[wallet['id']];

    // purchases, and the transfers that paid for them
    final transactions = [
      if (wallet != null)
        for (final t in ref.watch(transactionProvider.select((s) => s.transactionList)))
          if ('${(t['resource'] as Map?)?['id']}' == id || '${(t['destination'] as Map?)?['id']}' == id) t,
    ];

    final header = BaseReturnHeader(
      title: '${wallet?['name'] ?? 'کیف اعتباری'}',
      onReturn: _goBack,
      appendCorner: wallet == null
          ? null
          : Options(
              options: const [
                OptionItem(key: 'edit', text: 'ویرایش سقف و شرایط', icon: 'edit'),
                OptionItem(key: 'delete', text: 'حذف', icon: 'trash-bin'),
              ],
              onOptionClick: (key) => _handleMenuAction(key, wallet),
            ),
    );

    return PageLayout(
      key: ValueKey('credit-wallet-detail-$id'),
      header: header,
      builder: (context, insets) => wallet == null || statement == null
          ? Padding(
              padding: insets + EdgeInsets.symmetric(vertical: space(6), horizontal: space(4)),
              child: _emptyText(p, 'این کیف پول پیدا نشد.'),
            )
          : TitledTransactionList(
              transactions: transactions,
              insets: insets,
              above: Padding(
                padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), space(1)),
                child: _body(p, wallet, statement),
              ),
            ),
    );
  }

  Widget _emptyText(PoolatoColors p, String text) => Text(text,
      textAlign: TextAlign.center, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant));

  Widget _title(PoolatoColors p, String text) => Padding(
        padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
        child: Text(text, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
      );

  Widget _body(PoolatoColors p, Map<String, dynamic> wallet, CreditStatement statement) {
    final main = ref.watch(mainCurrencyProvider);
    final credit = wallet['credit'] as Map;
    final settlement = settlementOf(credit);
    String format(num value) {
      final shown = main.toMainUnit(value, wallet['currency']);
      return '${formatNumberWithCommas(shown.amount)} ${shown.currency ?? ''}';
    }

    final unpaidBills = getUnpaidBills(statement);
    final settledCount = statement.purchases.where((purchase) => purchase.next == null).length;
    final settlementText = settlement.fromDay == settlement.toDay
        ? 'روز ${settlement.toDay} هر ماه'
        : 'روز ${settlement.fromDay} تا ${settlement.toDay} هر ماه';
    // a service the user added has no preset name: it's the wallet's
    final providerName = findCreditProvider(credit['providerKey']).name;
    final installment = credit[creditInstallment];

    final children = <Widget>[
      CreditMeters(credits: creditsLeftOf(statement), currency: wallet['currency'], fullLabels: true, raised: true),
      _title(p, 'پرداخت بعدی'),
      if (unpaidBills.isNotEmpty)
        CreditBillCard(
          bill: unpaidBills.first,
          wallet: wallet,
          onPay: () => _openPayment(wallet, unpaidBills.first),
        )
      else
        Container(
          padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: _emptyText(p, 'پرداختی در پیش نداری'),
        ),
      if (statement.overpaid > 0)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: space(1)),
          child: Text('${format(statement.overpaid)} بیشتر از بدهی پرداخت شده و از خریدهای بعدی کم می‌شود.',
              style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
        ),
      if (unpaidBills.length > 1)
        _specs(p, [
          for (final bill in unpaidBills.skip(1))
            _row(p, formatSettlementRange(bill.dueDate, settlement), text: format(bill.remaining)),
        ]),
      if (statement.purchases.isNotEmpty) ...[
        _title(p, 'خریدهای اقساطی'),
        for (final purchase in statement.purchases)
          if (purchase.next != null || _showSettled)
            CreditPurchaseCard(
              key: ValueKey('credit-purchase-${purchase.id}'),
              purchase: purchase,
              currency: wallet['currency'],
              onOpen: () => _openPurchase(purchase.id),
            ),
        if (settledCount > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              button: true,
              child: GestureDetector(
                key: const ValueKey('credit-toggle-settled'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _showSettled = !_showSettled),
                child: Padding(
                  padding: EdgeInsets.all(space(1)),
                  child: Text('${_showSettled ? 'پنهان کردن تسویه‌شده‌ها' : 'نمایش تسویه‌شده‌ها'} ($settledCount)',
                      style: PoolatoTypography.vLabelMedium.copyWith(color: p.primary)),
                ),
              ),
            ),
          ),
      ],
      RemindersCard(
        target: {'type': 'credit', 'id': wallet['id']},
        title: 'یادآور پرداخت',
        subtitle: '${wallet['name']} · $settlementText',
        max: MAX_CREDIT_REMINDERS,
        dueNoun: 'مهلت پرداخت',
        hint: 'هر ماه برای پرداخت همان ماه تکرار می‌شود، اگر چیزی برای پرداخت مانده باشد.',
      ),
      _title(p, 'مشخصات کیف اعتباری'),
      _specs(p, [
        _row(p, 'سرویس‌دهنده', text: providerName.isNotEmpty ? providerName : '${wallet['name']}'),
        _row(p, 'مهلت پرداخت', text: settlementText),
        for (final kind in getCreditKinds(credit))
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(top: space(2.5)),
                child: Row(
                  children: [
                    CreditKindDot(kind),
                    SizedBox(width: space(1.5)),
                    Text('اعتبار ${creditKindLabels[kind]}',
                        style:
                            PoolatoTypography.vLabelMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                  ],
                ),
              ),
              _row(p, 'سقف اعتبار', text: format(toAmountNumber((credit[kind] as Map)['limit']))),
            ],
          ),
        if (installment is Map)
          _row(
            p,
            'اقساط مجاز',
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: space(1.5),
              runSpacing: space(1.5),
              children: [
                for (final count in installment['counts'] as List? ?? const [])
                  Container(
                    padding: EdgeInsets.symmetric(vertical: space(0.5), horizontal: space(2)),
                    decoration: BoxDecoration(
                      color: p.checkBadge('in_progress-bg'),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('$count ماه',
                        style: TextStyle(
                          fontFamily: kFontFamily,
                          fontSize: 11,
                          height: 16 / 11,
                          fontWeight: FontWeight.w700,
                          color: p.checkBadge('in_progress-fg'),
                        )),
                  ),
              ],
            ),
          ),
      ]),
      _title(p, 'تراکنش‌ها'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: space(3)), children[i]],
      ],
    );
  }

  Widget _specs(PoolatoColors p, List<Widget> rows) => Container(
        padding: EdgeInsets.fromLTRB(space(3.5), space(1), space(3.5), space(1.5)),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: i == rows.length - 1 ? null : Border(bottom: BorderSide(color: p.surfaceContainerHigh)),
                ),
                child: rows[i],
              ),
          ],
        ),
      );

  Widget _row(PoolatoColors p, String label, {String? text, Widget? child}) {
    final style = TextStyle(fontFamily: kFontFamily, fontSize: 13, height: 20 / 13, color: p.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(2.5)),
      child: Row(
        children: [
          Text(label, style: style),
          SizedBox(width: space(2)),
          Expanded(
            child: child ??
                Text(text ?? '',
                    textAlign: TextAlign.end, style: style.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
          ),
        ],
      ),
    );
  }
}
