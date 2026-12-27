// Port of views/tools/check/check.vue: the checks page. The type tabs with
// their counts, the applied filters as chips, and the checks in the chosen
// order: by date (under overdue, this month and later), by amount, by when
// they were added, or by hand (dragged by the handle). Changing the order
// slides the cards to their new places (FLIP).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/general/flip_reorder.dart';
import '../../../components/general/options.dart';
import '../../../components/shared/form_fields.dart';
import '../../../constants/check.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/check/check_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import 'check_card.dart';
import 'check_filters.dart';
import 'check_form_sheet.dart';

const Map<String, String> _dateGroupTitles = {
  'past': 'سررسید گذشته',
  'month': 'این ماه',
  'later': 'آینده',
};

/// The filter sheet's filters; the type tab has its own counts.
bool matchesSheetFilters(CheckFilters f, Rec check) {
  if (!f.showArchived && jsTruthy(check['isArchived'])) return false;
  if (f.banks.isNotEmpty && !f.banks.any((b) => b['key'] == (check['bank'] as Map?)?['key'])) return false;
  if (f.statuses.isNotEmpty && !f.statuses.contains(check['status'])) return false;
  if (f.contacts.isNotEmpty) {
    final ids = {for (final c in check['contacts'] as List? ?? const []) (c as Map)['id']};
    if (!f.contacts.any((c) => ids.contains(c['id']))) return false;
  }
  return true;
}

/// The dragged list may be only some checks (a tab or a filter hides the
/// rest): they take the places the shown ones had, the hidden ones stay
/// where they were.
List<Rec> mergeDraggedOrder(List<Rec> all, List<Rec> dragged) {
  final shownIds = {for (final check in dragged) check['id']};
  final next = dragged.iterator;
  return [
    for (final check in all)
      if (shownIds.contains(check['id']) && next.moveNext()) next.current else check,
  ];
}

class CheckView extends ConsumerStatefulWidget {
  const CheckView({super.key});

  @override
  ConsumerState<CheckView> createState() => _CheckViewState();
}

class _CheckViewState extends ConsumerState<CheckView> with TickerProviderStateMixin, FlipReorder {
  // the dragged order, shown until the store has the new indexes
  List<Rec>? _dragged;

  @override
  void initState() {
    super.initState();
    showDragHandle = ref.read(checkProvider).sortMode == CHECK_SORT_MODES['MANUAL'];
  }

  void _addCheck() => showCheckFormSheet(context);

  // tapping a check opens its page
  void _openCheck(Rec check) =>
      context.pushNamed(RouteNames.checkDetail, pathParameters: {'id': '${check['id']}'});

  void _setFilters(CheckFilters filters) {
    _dragged = null;
    ref.read(checkProvider.notifier).setFilters(filters);
  }

  void _handleMenuAction(String key) {
    if (!CHECK_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(checkProvider).sortMode) return;
    animateReorder(() => ref.read(checkProvider.notifier).setSortMode(key));
    showDragHandleLater(key == CHECK_SORT_MODES['MANUAL']);
  }

  Future<void> _saveManualOrder(List<Rec> shown, int oldIndex, int newIndex) async {
    final reordered = [...shown];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    setState(() => _dragged = reordered);
    try {
      await ref
          .read(checkProvider.notifier)
          .reorderChecks(mergeDraggedOrder(ref.read(checkProvider).orderedChecks, reordered));
    } catch (error) {
      debugPrint('$error');
    }
    if (mounted) setState(() => _dragged = null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(checkProvider);
    final filters = state.filters;
    final sheetFiltered = [
      for (final c in state.orderedChecks)
        if (matchesSheetFilters(filters, c)) c,
    ];
    List<Rec> ofType(String type) =>
        type == 'all' ? sheetFiltered : [for (final c in sheetFiltered) if (c['type'] == type) c];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'چک‌ها',
            returnPath: '/tools',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: space(3),
              children: [
                BaseHeaderButton(
                  key: const ValueKey('checks-header-add'),
                  icon: 'add',
                  label: 'افزودن چک',
                  onPressed: _addCheck,
                ),
                BaseHeaderButton(
                  key: const ValueKey('checks-header-filter'),
                  icon: 'filter.outline',
                  label: 'فیلتر چک‌ها',
                  dot: filters.isActive,
                  onPressed: () {
                    _dragged = null;
                    showCheckFilters(context);
                  },
                ),
                Options(
                  size: 40,
                  iconSize: 20,
                  triggerColor: p.surfaceContainer,
                  iconColor: p.onSurface,
                  options: [
                    OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
                      for (final mode in CHECK_SORT_MODES.values)
                        OptionItem(
                          key: mode,
                          text: CHECK_SORT_MODE_MAPPER[mode]!,
                          icon: state.sortMode == mode ? 'tick' : null,
                        ),
                    ]),
                    // not built yet
                    const OptionItem(key: 'export', text: 'خروجی گرفتن از چک‌ها', icon: 'export', disabled: true),
                  ],
                  onOptionClick: _handleMenuAction,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.all(space(4)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BaseTabSwitcher(
                          // like the notes page's tabs
                          backgroundColor: p.onSurfaceVariant.withValues(alpha: 0.12),
                          value: filters.type,
                          tabs: [
                            (key: 'all', label: 'همه (${ofType('all').length})'),
                            (key: 'expense', label: 'پرداختی (${ofType('expense').length})'),
                            (key: 'income', label: 'دریافتی (${ofType('income').length})'),
                          ],
                          onChanged: (type) => _setFilters(filters.copyWith(type: type)),
                        ),
                        SizedBox(height: space(3)),
                        if (filters.isActive) ...[_chips(p, filters), SizedBox(height: space(3))],
                        ..._checks(p, state.sortMode, ofType(filters.type)),
                        SizedBox(height: space(1)),
                        AddCard(key: const ValueKey('checks-add-card'), text: 'افزودن چک جدید', onTap: _addCheck),
                      ],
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

  // the applied filters, each removable
  Widget _chips(PoolatoColors p, CheckFilters filters) {
    final color = p['on-primary-container'];
    final style = PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500);
    Widget chip(String key, String label, CheckFilters without) => Container(
          key: ValueKey('checks-chip-$key'),
          height: 32,
          padding: EdgeInsets.fromLTRB(space(1.5), 0, space(3), 0),
          decoration: BoxDecoration(color: p['primary-container'], borderRadius: BorderRadius.circular(999)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(color: color)),
              ),
              SizedBox(width: space(1.5)),
              Semantics(
                button: true,
                label: 'حذف فیلتر $label',
                child: GestureDetector(
                  key: ValueKey('checks-chip-remove-$key'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setFilters(without),
                  child: SizedBox(width: 20, height: 20, child: Center(child: BaseIcon('close', size: 14, color: color))),
                ),
              ),
            ],
          ),
        );
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: space(2),
            runSpacing: space(2),
            children: [
              for (final bank in filters.banks)
                chip('bank-${bank['key']}', '${bank['nameFA']}',
                    filters.copyWith(banks: [for (final b in filters.banks) if (b != bank) b])),
              for (final contact in filters.contacts)
                chip('contact-${contact['id']}', '${contact['name']}',
                    filters.copyWith(contacts: [for (final c in filters.contacts) if (c != contact) c])),
              for (final status in filters.statuses)
                chip('status-$status', CHECK_STATUS_MAPPER[status] ?? '',
                    filters.copyWith(statuses: [for (final s in filters.statuses) if (s != status) s])),
              if (filters.showArchived) chip('archived', 'آرشیو شده‌ها', filters.copyWith(showArchived: false)),
            ],
          ),
        ),
        SizedBox(width: space(2)),
        GestureDetector(
          key: const ValueKey('checks-chips-clear'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _setFilters(filters.cleared),
          child: Text('پاک کردن همه', style: style.copyWith(color: p.primary)),
        ),
      ],
    );
  }

  // every card carries the space(3) gap under it
  List<Widget> _checks(PoolatoColors p, String sortMode, List<Rec> checks) {
    if (sortMode == CHECK_SORT_MODES['NEAREST'] || sortMode == CHECK_SORT_MODES['FARTHEST']) {
      return _byDate(p, checks);
    }
    if (sortMode == CHECK_SORT_MODES['MANUAL']) {
      final shown = _dragged ?? checks;
      return [
        reorderableCards(
          itemCount: shown.length,
          keyOf: (index) => ValueKey(shown[index]['id']),
          onReorder: (oldIndex, newIndex) => _saveManualOrder(shown, oldIndex, newIndex),
          itemBuilder: (index, dragHandle) => _card(shown[index], dragHandle),
        ),
      ];
    }
    return [for (final check in checks) _card(check)];
  }

  // the checks are already in date order in these modes
  List<Widget> _byDate(PoolatoColors p, List<Rec> checks) {
    final today = getCurrentJalaaliDateTime();
    final todayKey = jalaaliDateKey(today);
    String monthOf(String date) => date.split('/').take(2).map(int.tryParse).join('/');
    String groupOf(String due) {
      if (jalaaliDateKey(due) < todayKey) return 'past';
      return monthOf(due) == monthOf(today) ? 'month' : 'later';
    }

    final groups = <(String, List<Rec>)>[];
    for (final check in checks) {
      final key = groupOf('${check['due']}');
      if (groups.isNotEmpty && groups.last.$1 == key) {
        groups.last.$2.add(check);
      } else {
        groups.add((key, [check]));
      }
    }

    return [
      for (final (key, items) in groups) ...[
        Padding(
          key: ValueKey('checks-group-$key'),
          padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), space(3)),
          child: Row(
            children: [
              Text(
                _dateGroupTitles[key]!,
                style: TextStyle(
                  fontFamily: kFontFamily,
                  fontSize: 13,
                  height: 20 / 13,
                  fontWeight: FontWeight.w700,
                  color: key == 'past' ? p.error : p.onSurface,
                ),
              ),
              SizedBox(width: space(2)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: key == 'past' ? p['error-container'] : p.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${items.length}',
                  style: TextStyle(
                    fontFamily: kFontFamily,
                    fontSize: 11,
                    height: 16 / 11,
                    fontWeight: FontWeight.w500,
                    color: key == 'past' ? p.error : p.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final check in items) _card(check),
      ],
    ];
  }

  Widget _card(Rec check, [Widget Function(Widget)? dragHandle]) => Padding(
        key: ValueKey('check-slot-${check['id']}'),
        padding: EdgeInsets.only(bottom: space(3)),
        child: flipCard(
          check['id'],
          CheckCard(
            check: check,
            showDragHandle: showDragHandle,
            dragHandle: dragHandle,
            onOpen: () => _openCheck(check),
          ),
        ),
      );
}
