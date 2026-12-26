// Port of components/view-component/tools/debt/debt-transaction-item.vue:
// one row of a contact's debt history, a transaction or a debt record
// ({ itemType, type, amount, currency, date, description, raw }). Toman and
// rial are shown in the main currency.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/jalaali_data.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../../common/base/base_icon.dart';

const _kindIcons = {
  'pay': 'arrow-down',
  'receive': 'arrow-down',
  'record': 'note.outline',
  'settlement': 'tick',
};

const _rialCurrencies = ['ریال', 'تومان'];

class DebtTransactionItem extends ConsumerWidget {
  const DebtTransactionItem({super.key, required this.item, this.contact, this.onTap});

  final Map<String, dynamic> item;
  final Map<String, dynamic>? contact;
  final VoidCallback? onTap;

  Map get _raw => item['raw'] is Map ? item['raw'] as Map : const {};

  // pay: money went to the contact; receive: it came from them; record: a
  // debt or claim written down without money moving
  // settlement: a record written by "settle without money"
  String get _kind {
    if (item['itemType'] == 'debt') return _raw['isSettlement'] == true ? 'settlement' : 'record';
    if (item['type'] == 'transfer') {
      if ((_raw['destination'] as Map?)?['id'] == contact?['id']) return 'pay';
      if ((_raw['resource'] as Map?)?['id'] == contact?['id']) return 'receive';
    }
    return 'record';
  }

  String get _title {
    final kind = _kind;
    final contactName = '${contact?['name'] ?? ''}';
    if (kind == 'settlement') return 'تسویه بدون انتقال پول';
    if (item['itemType'] == 'debt') {
      return item['type'] == 'debt' ? 'بدهی به $contactName' : 'طلب از $contactName';
    }
    final from = (_raw['resource'] as Map?)?['name'];
    final to = (_raw['destination'] as Map?)?['name'];
    if (kind == 'pay') return jsTruthy(from) ? 'پرداخت از $from به $to' : 'پرداخت به $to';
    if (kind == 'receive') return jsTruthy(to) ? 'دریافت از $from به $to' : 'دریافت از $from';
    if (item['type'] == 'expense') return 'هزینه از حساب ${from ?? ''}';
    if (item['type'] == 'income') return 'درآمد به حساب ${from ?? ''}';
    return contactName;
  }

  // "۱ دی · بابت بلیط"
  String get _meta {
    final parts = '${item['date'] ?? ''}'.split(' ')[0].split('/').map((s) => int.tryParse(s) ?? 0).toList();
    final month = parts.length > 1 ? parts[1] : 0;
    final day = parts.length > 2 ? parts[2] : 0;
    final date = month >= 1 && month <= 12 && day != 0 ? '$day ${JALAALI_MONTH_NAMES[month - 1]}' : '';
    return [date, item['description']].where(jsTruthy).join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final currency = '${item['currency'] ?? ''}';
    final n = jsNumber(item['amount'] ?? 0);
    final amount = n.isNaN ? 0 : n;
    final isRial = _rialCurrencies.contains(currency);
    final displayAmount = isRial ? main.convertToMainCurrency(amount, currency) : amount;
    final mainName = main.mainCurrency?['name'];
    final displayCurrency = isRial && jsTruthy(mainName) ? '$mainName' : currency;

    final kind = _kind;
    final (Color background, Color foreground) = switch (kind) {
      'pay' => (p['error-container'], p.error),
      'receive' => (p['success-container'], p['on-success-container']),
      'settlement' => (p['info-container'], p['on-info-container']),
      _ => (p.surfaceContainerHigh, p.onSurfaceVariant),
    };
    final icon = BaseIcon(_kindIcons[kind]!, size: 18, color: foreground);

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3.5))),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: background),
                child: kind == 'pay' ? RotatedBox(quarterTurns: 2, child: icon) : icon,
              ),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_title,
                        style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w500, color: p.onSurface)),
                    Text(_meta,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                  ],
                ),
              ),
              SizedBox(width: space(3)),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${formatNumberWithCommas(jsNumberToString(displayAmount))} '),
                  TextSpan(text: displayCurrency, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                ]),
                softWrap: false,
                style: TextStyle(
                    fontFamily: PoolatoTypography.bodyMedium.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
