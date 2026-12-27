// Port of components/view-component/dashboard/widgets/tx-messages.vue: the
// newest [size] bank SMS waiting to be confirmed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../composables/use_draft_transactions.dart';
import '../../../../router/config/route_names.dart';
import '../../../../services/sms_reader_service.dart';
import '../../../../stores/draft_transactions/draft_transactions_notifier.dart';
import '../../../../stores/resource/resource_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/is_premium_user_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../tools/messages/draft_parts.dart';
import 'widget_card.dart';

class TxMessagesWidget extends ConsumerWidget {
  const TxMessagesWidget({super.key, this.size = 3, this.onOpenActions});

  final int size;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final drafts = ref.watch(sortedDraftTransactionsProvider);
    final visibleDrafts = drafts.take(size).toList();
    return WidgetCard(
      widgetKey: 'tx-messages',
      title: '${drafts.length} پیامک جدید',
      routeLabel: 'همه تراکنش‌ها..',
      routeName: RouteNames.txMessagesList,
      onOpenActions: onOpenActions,
      child: !isPremiumUserSync()
          ? const DraftsPremiumRequired()
          : visibleDrafts.isEmpty
              ? _noContent(context, ref)
              : Column(
                  children: [
                    for (final (index, draft) in visibleDrafts.indexed)
                      _item(context, ref, p, draft, isLast: index == visibleDrafts.length - 1),
                  ],
                ),
    );
  }

  Widget _item(BuildContext context, WidgetRef ref, PoolatoColors p, Rec draft, {required bool isLast}) {
    return GestureDetector(
      key: ValueKey('dashboard-draft-${draft['id'] ?? draft['createdAt']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => openDraft(context, ref, draft),
      child: Container(
        padding: EdgeInsets.all(space(3)),
        decoration: BoxDecoration(border: isLast ? null : Border(bottom: BorderSide(color: p.border10))),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: space(1),
            children: [
              Expanded(
                child: Row(
                  spacing: space(2),
                  children: [
                    DraftResourceIcon(draft),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: space(1),
                        children: [
                          Row(children: [Expanded(child: DraftResourceName(draft)), DraftAmount(draft)]),
                          Row(children: [Expanded(child: DraftDate(draft)), DraftTypeChip(draft)]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              DraftDelete(width: 26, draftId: draft['id'], onDelete: () => deleteDraft(ref, draft)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _noContent(BuildContext context, WidgetRef ref) {
    if (!smsReaderService.isNative) {
      return const WidgetNoContent(icon: 'sms', text: 'خواندن پیامک‌های بانکی فقط در نسخه اندروید پشتیبانی می‌شود.');
    }
    final hasBankResourceWithSmsEnabled = ref.watch(resourceProvider.select((s) => s.allResources.any((resource) =>
        resource['type'] == 'bank' &&
        !jsTruthy(resource['isDeleted']) &&
        jsTruthy(resource['smsReadingEnabled']) &&
        (resource['smsPhoneNumbers'] as List? ?? const []).isNotEmpty)));
    if (hasBankResourceWithSmsEnabled) {
      return const WidgetNoContent(icon: 'sms', text: 'هیچ پیامک بانکی جدیدی برای شما شناسایی نشده است!');
    }
    return Column(
      children: [
        const WidgetNoContent(icon: 'sms', text: 'برای مشاهده پیامک‌های بانکی باید تنظیمات آن را فعال کنید.'),
        Padding(
          padding: EdgeInsets.symmetric(vertical: space(2)),
          child: GestureDetector(
            key: const ValueKey('dashboard-sms-settings'),
            onTap: () => context.pushNamed(RouteNames.txMessages),
            child: Container(
              padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(4)),
              decoration:
                  BoxDecoration(color: context.palette.primary, borderRadius: BorderRadius.circular(space(2))),
              child: Text(
                'تنظیم پیامک‌های بانکی',
                style: PoolatoTypography.bodyMedium
                    .copyWith(color: const Color(0xFFFAFAFA), fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
