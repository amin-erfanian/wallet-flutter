// Port of components/view-component/transactions/filter/transaction-filters.component.vue:
// the full filter sheet. The period strip on top; tab بازه زمانی: the first
// day of the period (monthly / weekly / yearly), the custom range, the
// period types (all but monthly are Plus); tab فیلترها: the wallets (the
// user's order, deleted last), the head categories of each type (a head
// takes its sub categories along) and the transaction types.
// Every change is written to the filter store right away, like the Vue
// v-model on the store's filter.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../libs/jalaali.dart' show jalaaliMonthLength;
import '../../../../constants/transfer_categories.dart';
import '../../../../modules/event_bus/event_bus.dart';
import '../../../../stores/category/category_notifier.dart';
import '../../../../stores/filter/filter_notifier.dart';
import '../../../../stores/resource/resource_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/is_premium_user_utilities.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/number_to_persian_ordinal.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_choice.dart';
import '../../../common/base/base_modal.dart';
import '../../../common/base/base_tab.dart';
import '../../../common/custom_picker.dart';
import '../../../general/date_picker.dart';
import 'periodic_filter_component.dart';

Future<void> showTransactionFilters(BuildContext context) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.full(),
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => const TransactionFilters(),
    );

/// The period types of the sheet, in order.
List<Rec> transactionPeriodTypes() => [
      monthlyPeriodType(),
      {'key': 'weekly', 'title': 'هفتگی', 'startDay': {'label': '', 'value': 0}, 'canMoveSelection': true},
      {'key': 'yearly', 'title': 'سالانه', 'startDay': {'label': '', 'value': 0}, 'canMoveSelection': true},
      {'key': 'lastSalary', 'title': 'از آخرین حقوق', 'hasLastSalary': true, 'canMoveSelection': false},
      {'key': 'last7Days', 'title': '7 روز گذشته', 'canMoveSelection': false},
      {'key': 'last30Days', 'title': '30 روز گذشته', 'canMoveSelection': false},
      {
        'options': 'انتخاب بازه زمانی دلخواه',
        'key': 'customPeriod',
        'title': 'بازه زمانی دلخواه',
        'canMoveSelection': false,
      },
      {'key': 'fromStart', 'title': 'از زمان شروع', 'canMoveSelection': false},
    ];

const List<String> _weekDays = ['شنبه', 'یک‌شنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنج‌شنبه', 'جمعه'];
const List<String> _monthNames = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

/// startDayOptions of the period type.
List<PickerItem<int>> startDayOptions(Object? type) {
  if (type == 'weekly') {
    return [for (var i = 0; i < _weekDays.length; i++) PickerItem(label: _weekDays[i], value: i)];
  }
  final today = getCurrentJalaaliDateTime().split('/').map(int.parse).toList();
  if (type == 'monthly') {
    final maxDays = jalaaliMonthLength(today[0], today[1]);
    return [for (var i = 0; i < maxDays; i++) PickerItem(label: 'روز ${numberToPersianOrdinal(i + 1)}', value: i)];
  }
  if (type == 'yearly') {
    final options = <PickerItem<int>>[];
    var counter = 0;
    for (var m = 1; m <= 12; m++) {
      final daysInMonth = m < 7 ? 31 : 30;
      for (var d = 1; d <= daysInMonth; d++) {
        options.add(PickerItem(label: '${numberToPersianOrdinal(d)} ${_monthNames[m - 1]}', value: counter++));
      }
    }
    return options;
  }
  return const [];
}

class TransactionFilters extends ConsumerStatefulWidget {
  const TransactionFilters({super.key});

  @override
  ConsumerState<TransactionFilters> createState() => _TransactionFiltersState();
}

class _TransactionFiltersState extends ConsumerState<TransactionFilters> {
  int _currentTabIndex = 0;

  FilterNotifier get _store => ref.read(filterProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      _store.initializePeriodContextsIfNeeded();
      _store.ensureDates();
    });
  }

  Future<void> _handlePeriodTypeClick(Rec periodType) async {
    if (periodType['key'] == ref.read(filterProvider).periodType['key']) return;
    final isPremium = await isPremiumUser();
    // only monthly for free users
    if (!isPremium && periodType['key'] != 'monthly') {
      eventBus.publish(AppEvents.premiumPurchase, 'period-type');
      return;
    }
    _store.switchPeriodType(periodType);
  }

  void _handleStartDayClick(PickerItem<int> startDay) {
    final periodType = ref.read(filterProvider).periodType;
    _store.patchFilter({
      'periodType': {...periodType, 'startDay': {'label': startDay.label, 'value': startDay.value}},
    });
    // the date range follows the new start day
    _store.patchFilter({'date': ref.read(filterProvider).currentDateRange()});
  }

  Future<void> _pickCustomDate(String key) async {
    final date = ref.read(filterProvider).date;
    final picked = await showBaseModal<String>(
      context,
      contentWithPadding: false,
      builder: (modalContext) => DatePicker(
        value: date[key] as String?,
        onChanged: (value) => Navigator.of(modalContext).pop(value),
      ),
    );
    if (picked == null) return;
    final next = {...date, key: picked};
    _store.patchFilter({'date': next});
    // the custom period context follows the dates
    if (ref.read(filterProvider).periodType['key'] == 'customPeriod' && next['from'] != null && next['to'] != null) {
      _store.updateCustomPeriod(next['from'], next['to']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(filterProvider);
    return ColoredBox(
      color: p.surfaceContainer,
      child: CustomScrollView(
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickyHeader(
              height: 90,
              color: p.surfaceContainer,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: space(8)),
                child: Center(child: PeriodicFilter(filter: state.filter, store: _store, hasAnimation: false)),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(space(8), 0, space(8), space(8)),
            sliver: SliverToBoxAdapter(
              child: BaseTab(
                tabs: const ['بازه زمانی', 'فیلترها'],
                index: _currentTabIndex,
                onChanged: (i) => setState(() => _currentTabIndex = i),
                content: _currentTabIndex == 0 ? _periodTab(p, state) : _filtersTab(p, state),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(PoolatoColors p, String text) =>
      Text(text, style: TextStyle(fontFamily: kFontFamily, fontSize: 18, fontWeight: FontWeight.w500, color: p.textOnMain10));

  Widget _heading(PoolatoColors p, String title, {String? action, VoidCallback? onAction, Key? actionKey}) => Container(
        padding: EdgeInsets.symmetric(vertical: space(4)),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
        child: Row(
          children: [
            Expanded(child: _title(p, title)),
            if (action != null)
              GestureDetector(
                key: actionKey,
                onTap: onAction,
                child: Text(action, style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30)),
              ),
          ],
        ),
      );

  Widget _periodTab(PoolatoColors p, FilterState state) {
    final periodType = state.periodType;
    final key = periodType['key'];
    final startDay = periodType['startDay'];
    final options = startDayOptions(key);
    PickerItem<int>? selectedStartDay;
    if (startDay is Map) {
      for (final o in options) {
        if (o.value == startDay['value']) selectedStartDay = o;
      }
    }

    Widget dateBox(String label, String dateKey) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
            GestureDetector(
              key: ValueKey('custom-$dateKey'),
              onTap: () => _pickCustomDate(dateKey),
              child: Container(
                padding: EdgeInsets.all(space(2)),
                decoration: BoxDecoration(color: p.secondary, borderRadius: BorderRadius.circular(space(2))),
                child: Text('${state.date[dateKey] ?? ''}',
                    style: PoolatoTypography.bodyMedium.copyWith(color: const Color(0xFFFFFFFF))),
              ),
            ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (['monthly', 'weekly', 'yearly'].contains(key))
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(4)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: EdgeInsets.only(bottom: space(2)), child: _title(p, 'اولین روز بازه زمانی')),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: space(4)),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(space(3))),
                  child: CustomPicker<int>(
                    key: ValueKey('start-day-$key'),
                    label: 'شروع در:',
                    items: options,
                    value: selectedStartDay,
                    onChanged: _handleStartDayClick,
                  ),
                ),
              ],
            ),
          ),
        if (key == 'customPeriod')
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(4)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: EdgeInsets.only(bottom: space(2)), child: _title(p, 'انتخاب بازه زمانی دلخواه')),
                Container(
                  padding: EdgeInsets.all(space(4)),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(space(2))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [dateBox('از:', 'from'), SizedBox(width: space(8)), dateBox('تا:', 'to')],
                  ),
                ),
              ],
            ),
          ),
        _heading(p, 'نوع بازه زمانی'),
        Padding(
          padding: EdgeInsets.symmetric(vertical: space(4)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final type in transactionPeriodTypes()) ...[
                GestureDetector(
                  key: ValueKey('period-type-${type['key']}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _handlePeriodTypeClick(type),
                  child: _periodItem(p, '${type['title']}', active: type['title'] == periodType['title']),
                ),
                SizedBox(height: space(2)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _periodItem(PoolatoColors p, String title, {required bool active}) => Container(
        padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
        decoration: BoxDecoration(
          color: active ? p.secondary : null,
          borderRadius: BorderRadius.circular(space(2)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: active ? const Color(0xFFFFFFFF) : p.textOnMain10)),
            ),
            // ::before content '\2713' on the left
            if (active)
              const SizedBox(
                width: 26,
                child: Text('✓', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Color(0xFFFFFFFF))),
              ),
          ],
        ),
      );

  Widget _filtersTab(PoolatoColors p, FilterState state) {
    final resourceState = ref.watch(resourceProvider);
    final sortedResources = ref.watch(sortedResourcesProvider);
    final categoryTree = ref.watch(categoryProvider.select((s) => s.allCategoriesTree));

    // In the user's chosen wallet order, deleted wallets last
    final order = {for (var i = 0; i < sortedResources.length; i++) sortedResources[i]['id']: i};
    int rank(Rec r) => r['isDeleted'] == true ? order.length + 1 : (order[r['id']] ?? order.length);
    final resourceList = [...resourceState.allResources];
    final indexed = [for (var i = 0; i < resourceList.length; i++) (i, resourceList[i])]
      ..sort((a, b) {
        final d = rank(a.$2) - rank(b.$2);
        return d != 0 ? d : a.$1 - b.$1;
      });
    final sortedResourceList = [for (final e in indexed) e.$2];
    final resourceIds = [for (final r in sortedResourceList) r['id']];

    List<Rec> sortDeletedLast(Iterable<Rec> items) {
      final list = [...items];
      final ix = [for (var i = 0; i < list.length; i++) (i, list[i])]
        ..sort((a, b) {
          final d = (a.$2['isDeleted'] == true ? 1 : 0) - (b.$2['isDeleted'] == true ? 1 : 0);
          return d != 0 ? d : a.$1 - b.$1;
        });
      return [for (final e in ix) e.$2];
    }

    // the head categories, and the transfers with contacts that count as the type
    List<Rec> headsOf(String type) => [
          for (final c in [...categoryTree, ...CONTACT_TRANSFER_CATEGORIES])
            if (c['type'] == type) c,
        ];
    final expenseHeads = headsOf('expense');
    final incomeHeads = headsOf('income');

    List<Object?> groupIds(Rec head) => [head['id'], for (final child in head['subCategories'] as List? ?? const []) (child as Map)['id']];
    final selectedCategories = state.categoryIds.toSet();
    bool isHeadSelected(Rec head) => groupIds(head).every(selectedCategories.contains);

    void setHeadSelected(Rec head, bool checked) {
      final current = [...state.categoryIds];
      for (final id in groupIds(head)) {
        if (checked) {
          if (!current.contains(id)) current.add(id);
        } else {
          current.remove(id);
        }
      }
      _store.patchFilter({'categoryIds': current});
    }

    void toggleAllCategories(List<Rec> heads) {
      final allSelected = heads.every(isHeadSelected);
      final ids = {for (final h in heads) ...groupIds(h)};
      if (allSelected) {
        _store.patchFilter({'categoryIds': [for (final id in state.categoryIds) if (!ids.contains(id)) id]});
      } else {
        _store.patchFilter({'categoryIds': {...state.categoryIds, ...ids}.toList()});
      }
    }

    Widget name(String text, {bool deleted = false}) => Text.rich(
          TextSpan(children: [
            TextSpan(text: '$text '),
            TextSpan(
              text: deleted ? '(حذف شده)' : '',
              style: TextStyle(fontSize: 12, color: p['warning']),
            ),
          ]),
          style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10),
        );

    Widget item(Widget child) => Padding(
          padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
          child: child,
        );

    Widget itemsTitle(String type, VoidCallback onToggle, String toggleKey) => Row(
          children: [
            Expanded(child: Text(type, style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain20))),
            GestureDetector(
              key: ValueKey(toggleKey),
              onTap: onToggle,
              child: Text('انتخاب همه', style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30)),
            ),
          ],
        );

    Widget headCheckbox(Rec head) => item(BaseCheckbox<Object?>(
          key: ValueKey('filter-category-${head['id']}'),
          value: head['id'],
          selected: isHeadSelected(head) ? [head['id']] : const [],
          onChanged: (selected) => setHeadSelected(head, selected.contains(head['id'])),
          child: name('${head['name']}', deleted: head['isDeleted'] == true),
        ));

    Widget items(List<Widget> children) => Padding(
          padding: EdgeInsets.symmetric(vertical: space(4)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: space(2)), children[i]],
            ],
          ),
        );

    const allTypes = ['income', 'expense', 'transfer'];
    const typeNames = {'income': 'درآمد', 'expense': 'هزینه', 'transfer': 'انتقال'};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          p,
          'منابع مالی',
          action: 'انتخاب همه',
          actionKey: const ValueKey('filter-all-resources'),
          onAction: () => _store.patchFilter({
            'resourceIds': state.resourceIds.length == resourceIds.length ? <Object?>[] : resourceIds,
          }),
        ),
        items([
          for (final resource in sortedResourceList)
            item(BaseCheckbox<Object?>(
              key: ValueKey('filter-resource-${resource['id']}'),
              value: resource['id'],
              selected: state.resourceIds,
              onChanged: (selected) => _store.patchFilter({'resourceIds': selected}),
              child: name('${resource['name']}', deleted: resource['isDeleted'] == true),
            )),
        ]),
        _heading(p, 'دسته‌بندی‌ها'),
        items([
          itemsTitle('دسته‌بندی‌های خرج', () => toggleAllCategories(expenseHeads), 'filter-all-expense'),
          for (final head in sortDeletedLast(expenseHeads)) headCheckbox(head),
          itemsTitle('دسته‌بندی‌های درآمد', () => toggleAllCategories(incomeHeads), 'filter-all-income'),
          for (final head in sortDeletedLast(incomeHeads)) headCheckbox(head),
        ]),
        _heading(
          p,
          'نوع تراکنش',
          action: 'انتخاب همه',
          actionKey: const ValueKey('filter-all-types'),
          onAction: () => _store.patchFilter({
            'types': state.types.length == allTypes.length ? <Object?>[] : [...allTypes],
          }),
        ),
        items([
          for (final type in allTypes)
            item(BaseCheckbox<Object?>(
              key: ValueKey('filter-type-$type'),
              value: type,
              selected: state.types,
              onChanged: (selected) => _store.patchFilter({'types': selected}),
              child: name(typeNames[type]!),
            )),
        ]),
      ],
    );
  }
}

class _StickyHeader extends SliverPersistentHeaderDelegate {
  _StickyHeader({required this.height, required this.color, required this.child});

  final double height;
  final Color color;
  final Widget child;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      ColoredBox(color: color, child: child);

  @override
  bool shouldRebuild(_StickyHeader old) => old.child != child || old.color != color || old.height != height;
}
