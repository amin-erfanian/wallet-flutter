// What notes.vue and check.vue share: the FLIP animation that slides cards
// from their old places to a new order (animateReorder), the delayed drag
// handle, and the collapsing handle itself.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

const int kReorderAnimationMs = 500;

/// a pause after the cards settle, before the handle moves
const int kHandleDelayMs = kReorderAnimationMs + 300;

/// Cards wrapped in [flipCard] are matched by id across the whole page, so
/// they slide also when the grouping around them changes.
mixin FlipReorder<T extends StatefulWidget> on State<T>, TickerProviderStateMixin<T> {
  final Map<Object?, GlobalKey> _cardKeys = {};
  Map<Object?, double> _offsets = const {};
  late final AnimationController _flip =
      AnimationController(vsync: this, duration: const Duration(milliseconds: kReorderAnimationMs));

  /// Shown/hidden only once the cards finished moving to the new order, so
  /// the handle doesn't shift them sideways mid-animation
  bool showDragHandle = false;
  Timer? _dragHandleTimer;

  void showDragHandleLater(bool active, [int delayMs = kHandleDelayMs]) {
    _dragHandleTimer?.cancel();
    _dragHandleTimer = Timer(Duration(milliseconds: delayMs), () {
      if (mounted) setState(() => showDragHandle = active);
    });
  }

  @override
  void dispose() {
    _dragHandleTimer?.cancel();
    _flip.dispose();
    super.dispose();
  }

  double? _topOf(Object? id) {
    final box = _cardKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  /// A change that saves first (moving a note to the other tab) is awaited.
  Future<void> animateReorder(FutureOr<void> Function() reorder) async {
    final oldTops = {for (final id in _cardKeys.keys) id: _topOf(id)};
    await reorder();
    if (!mounted) return;
    setState(() => _offsets = const {});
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
      setState(() => _offsets = offsets);
      _flip.forward(from: 0);
    });
  }

  Widget flipCard(Object? id, Widget child) {
    final offset = _offsets[id] ?? 0;
    return AnimatedBuilder(
      animation: _flip,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _flip.isAnimating ? offset * (1 - Curves.ease.transform(_flip.value)) : 0),
        child: child,
      ),
      child: KeyedSubtree(key: _cardKeys.putIfAbsent(id, GlobalKey.new), child: child),
    );
  }

  /// The hand-ordered list: cards dragged by the handle [itemBuilder] gets.
  Widget reorderableCards({
    required int itemCount,
    required Key Function(int index) keyOf,
    required void Function(int oldIndex, int newIndex) onReorder,
    required Widget Function(int index, Widget Function(Widget handle) dragHandle) itemBuilder,
  }) =>
      ReorderableCards(itemCount: itemCount, keyOf: keyOf, onReorder: onReorder, itemBuilder: itemBuilder);
}

/// Cards dragged into an order by the handle [itemBuilder] gets.
class ReorderableCards extends StatelessWidget {
  const ReorderableCards({
    super.key,
    required this.itemCount,
    required this.keyOf,
    required this.onReorder,
    required this.itemBuilder,
  });

  final int itemCount;
  final Key Function(int index) keyOf;
  final void Function(int oldIndex, int newIndex) onReorder;
  final Widget Function(int index, Widget Function(Widget handle) dragHandle) itemBuilder;

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        buildDefaultDragHandles: false,
        itemCount: itemCount,
        onReorderItem: onReorder,
        proxyDecorator: (child, index, animation) =>
            Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
        itemBuilder: (context, index) => KeyedSubtree(
          key: keyOf(index),
          child: itemBuilder(
            index,
            (handle) => ReorderableDragStartListener(index: index, child: handle),
          ),
        ),
      );
}

/// A card's 22px drag handle and the gap after it; collapsed, so
/// showing/hiding it slides the content instead of jumping.
class CardDragHandle extends StatelessWidget {
  const CardDragHandle({super.key, required this.shown, this.wrap, this.gap = 3});

  final bool shown;

  /// in space() units
  final double gap;

  /// wraps the icon in its drag listener
  final Widget Function(Widget handle)? wrap;

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 250);
    final Widget icon = BaseIcon('drag', size: 22, color: context.palette.textOnMain30);
    return AnimatedContainer(
      duration: duration,
      curve: Curves.ease,
      width: shown ? 22 + space(gap) : 0,
      child: AnimatedOpacity(
        duration: duration,
        curve: Curves.ease,
        opacity: shown ? 1 : 0,
        child: UnconstrainedBox(
          constrainedAxis: Axis.vertical,
          alignment: AlignmentDirectional.centerStart,
          clipBehavior: Clip.hardEdge,
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: space(gap)),
            child: shown && wrap != null ? wrap!(icon) : icon,
          ),
        ),
      ),
    );
  }
}
