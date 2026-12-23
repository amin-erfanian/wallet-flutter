// Port of components/view-component/dashboard/widgets/latest-transactions.vue:
// the newest transactions (3); tapping one opens edit transaction.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../transactions/edit_transaction/edit_transaction.dart';
import '../transaction_component.dart';
import 'widget_card.dart';

Map<String, dynamic>? _asRec(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;

class LatestTransactionsWidget extends ConsumerWidget {
  const LatestTransactionsWidget({super.key, this.count = 3, this.onOpenActions});

  final int count;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    // the store keeps the list sorted newest first across visits
    final sliced = ref.watch(sortedTransactionListProvider).take(count).toList();
    return WidgetCard(
      widgetKey: 'latest-transactions',
      title: 'آخرین تراکنش‌ها',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'transactions',
      routeQuery: const {'displayType': 'list'},
      onOpenActions: onOpenActions,
      child: sliced.isEmpty
          ? const WidgetNoContent(icon: 'category', text: 'هیچ تراکنشی ندارید!')
          : Column(
              children: [
                for (var i = 0; i < sliced.length; i++)
                  Container(
                    key: ValueKey('latest-${sliced[i]['id']}'),
                    decoration: BoxDecoration(
                      border: i < sliced.length - 1 ? Border(bottom: BorderSide(color: p.border10)) : null,
                    ),
                    child: DashboardTransaction(
                      type: sliced[i]['type'] as String?,
                      category: _asRec(sliced[i]['category']),
                      resource: _asRec(sliced[i]['resource']),
                      description: '${sliced[i]['description'] ?? ''}',
                      amount: sliced[i]['amount'],
                      date: sliced[i]['date'] as String?,
                      onTap: () => showEditTransaction(context, {...sliced[i]}),
                    ),
                  ),
              ],
            ),
    );
  }
}
