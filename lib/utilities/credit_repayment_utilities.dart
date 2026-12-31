// Port of utilities/credit-repayment.utilities.js.
import '../constants/credit_wallets.dart';
import 'credit_bill_utilities.dart';
import 'credit_wallet_utilities.dart';
import 'data_convertor_utilities.dart';
import 'rec.dart';

/// The purchase form's repayment choices, amounts as typed (with commas).
class CreditRepayment {
  const CreditRepayment({
    required this.walletId,
    required this.kind,
    this.count,
    this.dueOn = dueOnMonthStart,
    this.downPayment = '',
    this.installmentAmount = '',
    this.source,
  });

  final Object? walletId;
  final String kind;
  final int? count;
  final String dueOn;
  final String downPayment;
  final String installmentAmount;

  /// The wallet the down payment is paid from.
  final Rec? source;
}

/// The plan of these choices, in the unit they're typed in.
PurchasePlan getRepaymentPlan(CreditRepayment repayment, {required num amount, required String date}) =>
    buildPurchasePlan(
      kind: repayment.kind,
      count: repayment.count ?? 1,
      downPayment: toAmountNumber(repayment.downPayment),
      installmentAmount: toAmountNumber(repayment.installmentAmount),
      amount: amount,
      date: date,
      dueOn: repayment.dueOn,
    );

/// What a purchase is saved with: [fields] over the transaction's own, and
/// the down payment's [source]; or why it can't be.
typedef CreditPurchaseFields = ({Rec fields, Rec? source, String? error});

/// What a purchase on a credit wallet is saved with: its plan and, as the
/// commission, what the service charges over the amount. [transaction] is
/// the form's, its amount as typed; [convert] is to the wallet's own unit.
CreditPurchaseFields getCreditPurchaseFields(
    Rec transaction, CreditRepayment repayment, num Function(num value) convert) {
  CreditPurchaseFields refused(String error) => (fields: const {}, source: null, error: error);

  final wallet = Map<String, dynamic>.from(transaction['resource'] as Map);
  final plan =
      getRepaymentPlan(repayment, amount: toAmountNumber(transaction['amount']), date: '${transaction['date']}');
  if (plan.error != null) return refused(plan.error!);

  final credit = plan.credit!;
  final hasDownPayment = toAmountNumber(credit['downPayment']) != 0;
  final source = hasDownPayment ? repayment.source : null;
  if (hasDownPayment && source == null) {
    return refused('کیف پولی که پیش‌پرداخت از آن کم می‌شود را انتخاب کنید.');
  }
  // one transfer has one amount, so both wallets are in the same unit
  if (source != null && source['currency'] != wallet['currency']) {
    return refused('پیش‌پرداخت باید از کیف پولی به ${wallet['currency']} باشد.');
  }

  return (
    source: source,
    fields: {
      'credit': convertPurchaseCredit(credit, convert),
      'hasCommission': plan.fee > 0,
      'commissionAmount': plan.fee != 0 ? formatNumberWithCommas(convert(plan.fee)) : '',
    },
    error: null,
  );
}

/// The choices a saved purchase was made with, back in the shown unit; null
/// for a transaction that isn't one.
CreditRepayment? toRepayment(Rec transaction, Rec? downPaymentSource, num Function(num value) convert) {
  final credit = transaction['credit'];
  if (credit is! Map || credit['kind'] is! String) return null;
  String toTyped(Object? value) {
    final amount = toAmountNumber(value);
    return amount == 0 ? '' : formatNumberWithCommas(convert(amount));
  }

  final isInstallment = credit['kind'] == creditInstallment;
  final resource = transaction['resource'];
  return CreditRepayment(
    walletId: resource is Map ? resource['id'] : null,
    kind: '${credit['kind']}',
    count: isInstallment ? creditInt(credit['count'], 1) : null,
    dueOn: '${credit['dueOn'] ?? dueOnMonthStart}',
    downPayment: isInstallment ? toTyped(credit['downPayment']) : '',
    installmentAmount: isInstallment ? toTyped(credit['installmentAmount']) : '',
    source: downPaymentSource,
  );
}
