// Port of views/tools/contacts/contacts.vue (route contacts): the people
// page. Header: add and the sort menu (by name, or by hand: dragged by the
// handle). Each card: the face, name, phone, membership badge and dots
// (edit / delete); swipe right edits, left deletes (after a confirmation).
// Changing the order slides the cards to their new places (FLIP).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/action_bottom_sheet.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/options.dart';
import '../../../components/general/swipe_action.dart';
import '../../../components/view_component/tools/contacts/contact_form_sheet.dart';
import '../../../constants/contact_sort.dart';
import '../../../stores/contacts/contacts_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

/// Port of components/view-component/tools/contacts/presence-badge.vue: a
/// round badge saying whether the contact is a Poolato member.
class PresenceBadge extends StatelessWidget {
  const PresenceBadge({super.key, required this.presence});
  final Object? presence;

  static const Map<String, ({String icon, String tooltip})> _badgeMap = {
    'registered': (icon: 'tick', tooltip: 'عضو پولاتو'),
    'non-registered': (icon: 'danger', tooltip: 'عدم عضویت در پولاتو'),
    'unknown': (icon: 'question', tooltip: 'عضویت نامشخص'),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final key = _badgeMap.containsKey(presence) ? '$presence' : 'unknown';
    final badge = _badgeMap[key]!;
    final color = switch (key) {
      'registered' => p.success,
      'non-registered' => p.error,
      _ => p.warning,
    };
    return Tooltip(
      message: badge.tooltip,
      child: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        alignment: Alignment.center,
        child: BaseIcon(badge.icon, size: 16, color: p.textOnMain10),
      ),
    );
  }
}

class ContactsView extends ConsumerStatefulWidget {
  const ContactsView({super.key});

  @override
  ConsumerState<ContactsView> createState() => _ContactsViewState();
}

class _ContactsViewState extends ConsumerState<ContactsView> with SingleTickerProviderStateMixin {
  static const int _reorderAnimationMs = 500;

  List<Rec>? _draggedList;
  late bool _showDragHandle = ref.read(contactsProvider).sortMode == CONTACT_SORT_MODES['CUSTOM'];
  Timer? _dragHandleTimer;

  final Map<Object?, GlobalKey> _cardKeys = {};
  Map<Object?, double> _flipOffsets = {};
  late final AnimationController _flip =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _reorderAnimationMs));

  @override
  void dispose() {
    _dragHandleTimer?.cancel();
    _flip.dispose();
    super.dispose();
  }

  GlobalKey _cardKey(Object? id) => _cardKeys.putIfAbsent(id, GlobalKey.new);

  double? _topOf(Object? id) {
    final box = _cardKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  void _animateReorder(VoidCallback reorder) {
    final oldTops = {for (final id in _cardKeys.keys) id: _topOf(id)};
    reorder();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final offsets = <Object?, double>{};
      for (final id in _cardKeys.keys) {
        final oldTop = oldTops[id];
        final newTop = _topOf(id);
        if (oldTop == null || newTop == null || oldTop == newTop) continue;
        offsets[id] = oldTop - newTop;
      }
      if (offsets.isEmpty) return;
      setState(() => _flipOffsets = offsets);
      _flip.forward(from: 0);
    });
  }

  void _handleMenuAction(String key) {
    if (!CONTACT_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(contactsProvider).sortMode) return;
    _animateReorder(() => ref.read(contactsProvider.notifier).setSortMode(key));
    final active = key == CONTACT_SORT_MODES['CUSTOM'];
    _dragHandleTimer?.cancel();
    _dragHandleTimer = Timer(const Duration(milliseconds: _reorderAnimationMs), () {
      if (mounted) setState(() => _showDragHandle = active);
    });
  }

  Future<void> _updateOrder(List<Rec> list, int oldIndex, int newIndex) async {
    final reordered = [...list];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    setState(() => _draggedList = reordered);
    await ref.read(contactsProvider.notifier).reorderContacts([for (final c in reordered) c['id']], 'index');
    if (mounted) setState(() => _draggedList = null);
  }

  Future<void> _handleDeleteContact(Rec contact) => showConfirmationModal(
        context,
        variant: ConfirmationVariant.danger,
        title: 'آیا نسبت به حذف مخاطب اطمینان دارین؟',
        confirmText: 'حذف کن!',
        cancelText: 'نه! بیخیال',
        onConfirm: () => ref.read(contactsProvider.notifier).deleteContact(contact),
      );

  Future<void> _handleAlterBottomSheet(Rec contact) async {
    final action = await showAlterBottomAction(context, title: 'عملیات');
    if (!mounted) return;
    if (action == 'edit') showEditContact(context, {...contact});
    if (action == 'delete') _handleDeleteContact(contact);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(contactsProvider);
    final isReorderActive = state.sortMode == CONTACT_SORT_MODES['CUSTOM'];
    final sorted = state.sortedContacts;
    // sortedContacts is in the custom order (by index)
    final contacts = state.sortMode == CONTACT_SORT_MODES['NAME']
        ? ([for (var i = 0; i < sorted.length; i++) (i, sorted[i])]
              ..sort((a, b) {
                final c = '${a.$2['name'] ?? ''}'.compareTo('${b.$2['name'] ?? ''}');
                return c != 0 ? c : a.$1 - b.$1;
              }))
            .map((e) => e.$2)
            .toList()
        : sorted;
    final contactList = _draggedList ?? contacts;

    String? sortIcon(String mode) => state.sortMode == mode ? 'tick' : null;
    final menuOptions = [
      OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
        OptionItem(key: CONTACT_SORT_MODES['NAME']!, text: 'بر اساس نام', icon: sortIcon(CONTACT_SORT_MODES['NAME']!)),
        OptionItem(key: CONTACT_SORT_MODES['CUSTOM']!, text: 'دستی', icon: sortIcon(CONTACT_SORT_MODES['CUSTOM']!)),
      ]),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'مدیریت افراد',
            returnPath: '/tools',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BaseHeaderButton(
                  key: const ValueKey('contacts-header-add'),
                  icon: 'add',
                  label: 'افزودن فرد',
                  onPressed: () => showAddContact(context),
                ),
                SizedBox(width: space(3)),
                // matches the round header buttons
                Options(
                  size: 40,
                  iconSize: 20,
                  triggerColor: p.surfaceContainer,
                  iconColor: p.onSurface,
                  hasShadow: true,
                  options: menuOptions,
                  onOptionClick: _handleMenuAction,
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ListView(
                  padding: EdgeInsets.all(space(4)),
                  children: [
                    AnimatedBuilder(
                      animation: _flip,
                      builder: (context, _) => ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        buildDefaultDragHandles: false,
                        itemCount: contactList.length,
                        onReorderItem: (oldIndex, newIndex) => _updateOrder(contactList, oldIndex, newIndex),
                        proxyDecorator: (child, index, animation) =>
                            Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
                        itemBuilder: (context, index) {
                          final contact = contactList[index];
                          final id = contact['id'];
                          final offset = (_flipOffsets[id] ?? 0) * (1 - Curves.ease.transform(_flip.value));
                          return Padding(
                            key: ValueKey(id),
                            padding: EdgeInsets.only(bottom: space(4)),
                            child: Transform.translate(
                              offset: Offset(0, _flip.isAnimating ? offset : 0),
                              child: KeyedSubtree(key: _cardKey(id), child: _card(p, contact, index, isReorderActive)),
                            ),
                          );
                        },
                      ),
                    ),
                    _addCard(p),
                    if (state.sortedContacts.isEmpty)
                      Padding(
                        padding: EdgeInsets.fromLTRB(space(12), space(4), space(12), 0),
                        child: Column(
                          children: [
                            Text('هنوز هیچ فردی رو به لیست مخاطبینت اضافه نکردی!',
                                textAlign: TextAlign.center,
                                style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20)),
                            SizedBox(height: space(1)),
                            Text(
                              'با افزودن مخاطب میتونی از اون‌ها در ابزارهای بدهی و طلب، دنگ، اشتراک گذاری تراکنش‌ها و بودجه‌های مشترک استفاده کنی.',
                              textAlign: TextAlign.center,
                              style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration(PoolatoColors p) => BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(space(2)),
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      );

  Widget _card(PoolatoColors p, Rec contact, int index, bool isReorderActive) {
    const handleDuration = Duration(milliseconds: 250);
    return SwipeAction(
      key: ValueKey('contact-${contact['id']}'),
      borderRadius: BorderRadius.circular(space(2)),
      onSwipeLeft: () => _handleDeleteContact(contact),
      onSwipeRight: () => showEditContact(context, {...contact}),
      leftAction: const Text('ویرایش'),
      rightAction: const Text('حذف'),
      child: Container(
        padding: EdgeInsets.all(space(4)),
        decoration: _cardDecoration(p),
        child: Row(
          children: [
            // collapsed, with the row's gap cancelled, so showing/hiding it
            // slides the content instead of jumping
            AnimatedContainer(
              duration: handleDuration,
              width: _showDragHandle ? 22 + space(2) : 0,
              child: AnimatedOpacity(
                duration: handleDuration,
                opacity: _showDragHandle ? 1 : 0,
                child: UnconstrainedBox(
                  constrainedAxis: Axis.vertical,
                  alignment: AlignmentDirectional.centerStart,
                  clipBehavior: Clip.hardEdge,
                  child: ReorderableDragStartListener(
                    index: index,
                    enabled: isReorderActive && _showDragHandle,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: space(2)),
                      child: BaseIcon('drag', size: 22, color: p.textOnMain30),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon('${contact['color']}')),
              child: BaseIcon('${contact['icon']}', size: 20, color: p.textOnMinor10),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${contact['name'] ?? ''}',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                  Text('${contact['phone'] ?? ''}',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
                ],
              ),
            ),
            SizedBox(width: space(2)),
            SizedBox(width: 24, height: 24, child: PresenceBadge(presence: contact['presence'])),
            SizedBox(width: space(2)),
            GestureDetector(
              key: ValueKey('contact-dots-${contact['id']}'),
              onTap: () => _handleAlterBottomSheet(contact),
              child: SizedBox(
                width: 20,
                height: 20,
                child: RotatedBox(quarterTurns: 1, child: BaseIcon('dots', size: 20, color: p.textOnMain30)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addCard(PoolatoColors p) => GestureDetector(
        key: const ValueKey('contacts-add-card'),
        onTap: () => showAddContact(context),
        child: Container(
          padding: EdgeInsets.all(space(4)),
          decoration: _cardDecoration(p),
          child: Row(
            children: [
              Expanded(
                child: Text('افزودن مخاطب جدید', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
              ),
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p['background'], borderRadius: BorderRadius.circular(space(2))),
                child: BaseIcon('add', size: 20, color: p.textOnMain10),
              ),
            ],
          ),
        ),
      );
}
