// Port of views/tools/reminders/reminders.vue: every reminder, grouped by the
// type of its item. A row opens its item's page (a daily one has none), ×
// removes the reminder; one that won't fire again is greyed out with why.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/view_component/reminder/reminder_widgets.dart';
import '../../../index_db/checks.dart';
import '../../../index_db/loans.dart';
import '../../../index_db/simple_stores.dart' show idbGetContacts, idbGetNotes, idbGetResources;
import '../../../layout/page_layout.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../../utilities/error_reporter.dart';
import '../../../utilities/reminder_list_utilities.dart';

typedef _Items = ({List<Rec> loans, List<Rec> checks, List<Rec> contacts, List<Rec> notes, List<Rec> creditWallets});

class RemindersView extends ConsumerStatefulWidget {
  const RemindersView({super.key});

  @override
  ConsumerState<RemindersView> createState() => _RemindersViewState();
}

class _RemindersViewState extends ConsumerState<RemindersView> {
  // the items the reminders belong to, null until they're read
  _Items? _items;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    try {
      final (loans, checks, contacts, notes, resources) =
          await (idbGetLoans(), idbGetPopulatedChecks(), idbGetContacts(), idbGetNotes(), idbGetResources()).wait;
      if (!mounted) return;
      setState(() => _items = (
            loans: loans,
            checks: checks,
            contacts: contacts,
            notes: notes,
            creditWallets: resources.where(isCreditWallet).toList(),
          ));
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[Reminders] reading the items failed'});
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reminders = ref.watch(reminderProvider.select((s) => s.reminders));
    // a sync can bring reminders of new items while the page is open
    ref.listen(reminderProvider.select((s) => s.reminders), (_, _) => _loadItems());

    final items = _items;
    final groups = items == null
        ? const <ReminderGroup>[]
        : getReminderGroups(reminders,
            loans: items.loans,
            checks: items.checks,
            contacts: items.contacts,
            notes: items.notes,
            creditWallets: items.creditWallets);

    final children = <Widget>[
      if (items != null && groups.isEmpty) _empty(p),
      if (groups.isNotEmpty) const ReminderPermissionAlert(),
      for (final group in groups) ...[
        Padding(
          padding: EdgeInsets.fromLTRB(space(1), space(3), space(1), 0),
          child: Text(group.title,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, color: p.onSurfaceVariant)),
        ),
        for (final item in group.items) _row(p, group, item),
      ],
    ];

    return PageLayout(
      header: const BaseReturnHeader(title: 'همه یادآورها', returnPath: '/tools/settings'),
      builder: (context, insets) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(8)) + insets,
              itemCount: children.length,
              separatorBuilder: (_, _) => SizedBox(height: space(2)),
              itemBuilder: (_, i) => children[i],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(PoolatoColors p, ReminderGroup group, ReminderListItem item) {
    final isOff = item.state.isNotEmpty;
    final id = item.reminder['id'];
    return Container(
      key: ValueKey('reminders-row-$id'),
      constraints: const BoxConstraints(minHeight: 64),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r4x)),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              key: ValueKey('reminders-open-$id'),
              behavior: HitTestBehavior.opaque,
              onTap: item.route == null ? null : () => context.push(item.route!),
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: EdgeInsetsDirectional.only(top: space(2), bottom: space(2), start: space(4)),
                child: Row(
                  children: [
                    // it won't fire again: greyed out
                    BaseIcon(group.icon, size: 22, color: isOff ? p.onSurfaceVariant : p.primary),
                    SizedBox(width: space(3)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: kFontFamily,
                              fontSize: 14,
                              height: 22 / 14,
                              fontWeight: FontWeight.w500,
                              color: isOff ? p.onSurfaceVariant : p.onSurface,
                            ),
                          ),
                          Text(
                            item.label,
                            style: TextStyle(
                                fontFamily: kFontFamily, fontSize: 12, height: 18 / 12, color: p.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    if (isOff) ...[
                      SizedBox(width: space(3)),
                      Container(
                        padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
                        decoration: BoxDecoration(
                            color: p['surface-outline-variant'], borderRadius: BorderRadius.circular(Radii.pill)),
                        child: Text(item.state, style: PoolatoTypography.labelSmall.copyWith(color: p.onSurfaceVariant)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'حذف یادآور ${item.title}، ${item.label}',
            child: GestureDetector(
              key: ValueKey('reminders-remove-$id'),
              behavior: HitTestBehavior.opaque,
              onTap: () => ref.read(reminderProvider.notifier).deleteReminder(item.reminder),
              child: SizedBox.square(
                dimension: 48,
                child: Center(child: BaseIcon('close', size: 16, color: p.onSurfaceVariant)),
              ),
            ),
          ),
          SizedBox(width: space(1)),
        ],
      ),
    );
  }

  Widget _empty(PoolatoColors p) => Padding(
        padding: EdgeInsets.symmetric(vertical: space(16), horizontal: space(6)),
        child: Column(
          children: [
            BaseIcon('notification.outline', size: 40, color: p.onSurfaceVariant),
            SizedBox(height: space(4)),
            Text(
              'هنوز یادآوری ندارید. یادآور روزانه را از تنظیمات و یادآور قسط، چک، بدهی و یادداشت را از صفحه خودشان اضافه کنید.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 14, height: 26 / 14, color: p.onSurfaceVariant),
            ),
          ],
        ),
      );
}
