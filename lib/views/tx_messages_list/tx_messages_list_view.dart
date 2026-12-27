// Port of views/tx-messages-list/tx-messages-list-view.vue: the bank SMS
// waiting to be confirmed. A tap opens the add form filled in from one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_header_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_return_header.dart';
import '../../components/view_component/tools/messages/draft_parts.dart';
import '../../components/view_component/tools/messages/info.dart';
import '../../composables/use_draft_transactions.dart';
import '../../modules/event_bus/event_bus.dart' show PremiumPurchaseError;
import '../../stores/draft_transactions/draft_transactions_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/is_premium_user_utilities.dart';

class TxMessagesListView extends ConsumerStatefulWidget {
  const TxMessagesListView({super.key});

  @override
  ConsumerState<TxMessagesListView> createState() => _TxMessagesListViewState();
}

class _TxMessagesListViewState extends ConsumerState<TxMessagesListView> with SingleTickerProviderStateMixin {
  // tx-sync-spin 1s linear infinite
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 1));
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _spin.value = 0;
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _handleSync() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    _spin.repeat();
    try {
      await ref.read(draftTransactionsProvider.notifier).syncMissedSms(userInteraction: true);
    } on PremiumPurchaseError {
      // the paywall is open
    } finally {
      if (mounted) {
        _spin
          ..stop()
          ..value = 0;
        setState(() => _isSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final drafts = ref.watch(sortedDraftTransactionsProvider);
    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'پیامک‌های بانکی',
            returnPath: '/',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: space(3),
              children: [
                const MessagesInfo(),
                BaseHeaderButton(
                  key: const ValueKey('messages-sync'),
                  icon: 'refresh',
                  label: 'همگام‌سازی پیامک‌ها',
                  iconTurns: _spin,
                  onPressed: _handleSync,
                ),
              ],
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: _body(p, drafts),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(PoolatoColors p, List<Rec> drafts) {
    if (!isPremiumUserSync()) {
      return ListView(padding: EdgeInsets.all(space(4)), children: const [DraftsPremiumRequired()]);
    }
    if (drafts.isEmpty && !_isSyncing) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: space(2),
          children: [
            BaseIcon('sms', size: 48, color: p.border10),
            Text('هیچ پیامک بانکی تازه‌ای ندارید.', style: TextStyle(fontFamily: kFontFamily, color: p.textOnMain30)),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.all(space(4)),
      itemCount: drafts.length,
      separatorBuilder: (_, _) => SizedBox(height: space(2)),
      itemBuilder: (context, index) => _item(p, drafts[index]),
    );
  }

  Widget _item(PoolatoColors p, Rec draft) {
    return GestureDetector(
      key: ValueKey('draft-${draft['id'] ?? draft['createdAt']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => openDraft(context, ref, draft),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [DraftResourceName(draft), DraftDate(draft)],
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: space(1),
                children: [DraftAmount(draft), DraftTypeChip(draft)],
              ),
              DraftDelete(width: 32, draftId: draft['id'], onDelete: () => deleteDraft(ref, draft)),
            ],
          ),
        ),
      ),
    );
  }
}
