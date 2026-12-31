// Port of components/common/base/base-carousel.vue: a horizontal strip of
// items (gap 3, padding 7 at both ends, items up to 300px wide) plus an
// "add" item at the end, dragged sideways with momentum. Flutter's scroll
// physics replace the hand-written drag / friction (not pixel identical).
import 'package:flutter/material.dart';

import '../../../theme/typography.dart';

class BaseCarousel<T> extends StatelessWidget {
  const BaseCarousel({super.key, required this.items, required this.itemBuilder, this.addItem, this.isWide});

  final List<T> items;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// the add-item slot, after the items
  final Widget? addItem;

  /// An item that may be wider than the others' 300px.
  final bool Function(T item)? isWide;

  @override
  Widget build(BuildContext context) {
    Widget wrap(Widget child) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: child);
    final children = [
      for (final item in items)
        isWide?.call(item) ?? false ? itemBuilder(context, item) : wrap(itemBuilder(context, item)),
      if (addItem != null) wrap(addItem!),
    ];
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: space(7)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(width: space(3)),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
