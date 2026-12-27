// The pieces of a bank SMS row that tx-messages-list-view.vue and the
// dashboard's tx-messages.vue both style the same way.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_draft_transactions.dart';
import '../../../../composables/use_main_currency.dart';
import '../../../../modules/event_bus/event_bus.dart';
import '../../../../stores/shared/shared_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/rec.dart';
import '../../../common/base/base_icon.dart';

/// __resource-icon-wrapper
class DraftResourceIcon extends StatelessWidget {
  const DraftResourceIcon(this.draft, {super.key});
  final Rec draft;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: p.iconOrPrimary((draft['resource'] as Map?)?['color'])),
      child: BaseIcon(draftResourceIcon(draft), size: 16, color: p.textOnMinor10),
    );
  }
}

/// __title-text p
class DraftResourceName extends StatelessWidget {
  const DraftResourceName(this.draft, {super.key});
  final Rec draft;

  @override
  Widget build(BuildContext context) => Text(
        draftResourceName(draft),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: context.palette.textOnMain10),
      );
}

/// __date
class DraftDate extends StatelessWidget {
  const DraftDate(this.draft, {super.key});
  final Rec draft;

  @override
  Widget build(BuildContext context) => Text(
        formatDraftDateTime(draft),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: context.palette.textOnMain30),
      );
}

/// __amount-block
class DraftAmount extends ConsumerWidget {
  const DraftAmount(this.draft, {super.key});
  final Rec draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final amount = formatDraftAmount(draft, ref.watch(mainCurrencyProvider), ref.watch(defaultResourceProvider));
    // a very large amount shrinks instead of pushing the name out
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: space(1),
          children: [
            Text(amount, style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10)),
            Text(draftCurrency(draft),
                style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30)),
          ],
        ),
      ),
    );
  }
}

/// __type-chip
class DraftTypeChip extends StatelessWidget {
  const DraftTypeChip(this.draft, {super.key});
  final Rec draft;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (color, background) = switch (determineDraftType(draft)) {
      'expense' => (p.error, const Color.fromRGBO(235, 87, 87, 0.15)),
      'income' => (p.success, const Color.fromRGBO(46, 204, 113, 0.15)),
      _ => (p.textOnMain30, p.border10),
    };
    return Container(
      padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(space(4))),
      child: Text(draftTypeLabel(draft), style: TextStyle(fontFamily: kFontFamily, fontSize: 11, color: color)),
    );
  }
}

/// __separator and __delete
class DraftDelete extends StatelessWidget {
  const DraftDelete({super.key, required this.width, required this.onDelete, required this.draftId});
  final double width;
  final VoidCallback onDelete;
  final Object? draftId;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(width: 1, margin: EdgeInsets.symmetric(horizontal: space(2)), color: p.border10),
        SizedBox(width: space(1)),
        Semantics(
          button: true,
          label: 'حذف',
          child: GestureDetector(
            key: ValueKey('draft-delete-$draftId'),
            behavior: HitTestBehavior.opaque,
            onTap: onDelete,
            child: SizedBox(
              width: width,
              child: Center(child: BaseIcon('trash-bin', size: 18, color: p.textOnMain30)),
            ),
          ),
        ),
      ],
    );
  }
}

/// __premium-required: shown instead of the messages without Plus.
class DraftsPremiumRequired extends StatelessWidget {
  const DraftsPremiumRequired({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.all(space(2)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(1),
        children: [
          Text(
            'اشتراک شما به پایان رسیده، جهت ثبت پیامک بانکی اشتراک رو تمدید کن.',
            textAlign: TextAlign.justify,
            style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: GestureDetector(
              key: const ValueKey('drafts-renew-premium'),
              // Vue opens the paywall with the loans' text here (sic)
              onTap: () => eventBus.publish(AppEvents.premiumPurchase, 'loan'),
              child: Container(
                padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
                decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(space(2))),
                child: Text('تمدید اشتراک',
                    style: PoolatoTypography.bodyMedium.copyWith(color: const Color(0xFFFAFAFA))),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
