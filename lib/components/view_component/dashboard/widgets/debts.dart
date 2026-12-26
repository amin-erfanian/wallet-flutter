// Port of components/view-component/dashboard/widgets/debts.vue: the first
// [size] contacts (in the contacts page's order) with debt records,
// transfers or a balance; each with how many rows they have and their
// whole balance in the main currency.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../stores/contacts/contacts_notifier.dart';
import '../../../../stores/debt/debt_notifier.dart';
import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/contact_balances.dart' show contactTotalInMain;
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../../common/base/base_icon.dart';
import 'widget_card.dart';

class DebtsWidget extends ConsumerWidget {
  const DebtsWidget({super.key, this.size = 3, this.onOpenActions});

  final int size;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final groupedDebts = ref.watch(groupedDebtsProvider);
    final contacts = ref.watch(sortedContactsProvider);
    final transactionList = ref.watch(transactionProvider.select((s) => s.transactionList));
    final mainName = jsTruthy(main.mainCurrency?['name']) ? '${main.mainCurrency!['name']}' : 'تومان';

    final totals = {for (final c in contacts) c['id']: contactTotalInMain(c, groupedDebts, main)};

    // One pass over the raw list instead of one filter per contact
    final contactIds = {for (final c in contacts) c['id']};
    final counts = <Object?, int>{};
    for (final transaction in transactionList) {
      final resourceId = (transaction['resource'] as Map?)?['id'];
      final destinationId = (transaction['destination'] as Map?)?['id'];
      if (contactIds.contains(resourceId)) counts[resourceId] = (counts[resourceId] ?? 0) + 1;
      if (destinationId != resourceId && contactIds.contains(destinationId)) {
        counts[destinationId] = (counts[destinationId] ?? 0) + 1;
      }
    }
    int itemCount(Object? id) => (groupedDebts[id]?.debts.length ?? 0) + (counts[id] ?? 0);

    final shown = [
      for (final c in contacts)
        if (itemCount(c['id']) > 0 || (totals[c['id']] ?? 0) != 0) c,
    ].take(size).toList();

    final body = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20);
    return WidgetCard(
      widgetKey: 'debts',
      title: 'بدهی و طلب',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'debt',
      onOpenActions: onOpenActions,
      child: shown.isEmpty
          ? const WidgetNoContent(icon: 'deal', text: 'هیچ بدهی یا طلبی ندارید!')
          : Column(
              children: [
                for (final (i, contact) in shown.indexed)
                  () {
                    final total = totals[contact['id']] ?? 0;
                    return Container(
                      key: ValueKey('dashboard-debt-${contact['id']}'),
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                      decoration: BoxDecoration(
                        border: i == shown.length - 1 ? null : Border(bottom: BorderSide(color: p.border10)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(contact['color'] as String?)),
                            child: BaseIcon('${contact['icon']}', size: 24, color: const Color(0xFFFAFAFA)),
                          ),
                          SizedBox(width: space(3)),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text('${contact['name'] ?? ''}',
                                          maxLines: 1,
                                          softWrap: false,
                                          overflow: TextOverflow.ellipsis,
                                          style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                                    ),
                                    SizedBox(width: space(1)),
                                    Text('(${itemCount(contact['id'])} تراکنش)',
                                        softWrap: false,
                                        style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                                  ],
                                ),
                                total == 0
                                    ? Text('در مجموع بی حساب', style: body)
                                    : Text.rich(
                                        TextSpan(children: [
                                          TextSpan(
                                              text:
                                                  'مجموعا ${formatNumberWithCommas(jsNumberToString(total.abs()))} $mainName '),
                                          TextSpan(
                                            text: total > 0 ? 'طلبکار' : 'بدهکار',
                                            style: TextStyle(color: total > 0 ? p.success : p.error),
                                          ),
                                          const TextSpan(text: ' هستی'),
                                        ]),
                                        style: body,
                                      ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }(),
              ],
            ),
    );
  }
}
