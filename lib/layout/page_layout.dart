// Port of layout/page-layout.vue: every page's frame. The page's content
// passes behind its header and the floating footer, and reaches the bottom of
// the screen. In Vue the page is one scroll area with a sticky header; here
// the header lies over the body, and the body gets the room to leave for the
// header and for the page's end as [insets], to add to its scroll padding.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/poolato_colors.dart';
import '../theme/typography.dart';

/// `--footer-height`
const double kFooterHeight = 64;

/// `--footer-bottom`: clear of the navigation bar, with a small gap above it.
double footerBottom(double safeAreaBottom) => math.max(space(4), space(2) + safeAreaBottom);

/// `--page-bottom-space`: the room a page leaves at its own end, as the
/// bottom padding of its MediaQuery. The navigation bar's, or the floating
/// footer's on the pages that show it.
class PageBottomSpace extends StatelessWidget {
  const PageBottomSpace({super.key, required this.hasFooter, required this.child});

  final bool hasFooter;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = hasFooter ? kFooterHeight + footerBottom(media.padding.bottom) + space(4) : media.padding.bottom;
    return MediaQuery(data: media.copyWith(padding: media.padding.copyWith(bottom: bottom)), child: child);
  }
}

class PageLayout extends StatelessWidget {
  const PageLayout({super.key, required this.header, required this.builder});

  final Widget header;

  /// Builds the page's scroll area, as large as the page.
  final Widget Function(BuildContext context, EdgeInsets insets) builder;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: context.palette.surface,
      child: CustomMultiChildLayout(
        delegate: _PageLayoutDelegate(),
        children: [
          LayoutId(
            id: _Slot.body,
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              child: LayoutBuilder(
                builder: (context, constraints) => builder(
                  context,
                  EdgeInsets.only(top: (constraints as _BodyConstraints).headerHeight, bottom: bottom),
                ),
              ),
            ),
          ),
          LayoutId(id: _Slot.header, child: KeyedSubtree(key: const ValueKey('page-header'), child: header)),
        ],
      ),
    );
  }
}

enum _Slot { header, body }

/// Tells the body the header's height, like the Scaffold does when its body
/// extends behind the app bar.
class _BodyConstraints extends BoxConstraints {
  _BodyConstraints(Size size, this.headerHeight) : super.tightFor(width: size.width, height: size.height);

  final double headerHeight;

  @override
  bool operator ==(Object other) =>
      super == other && other is _BodyConstraints && other.headerHeight == headerHeight;

  @override
  int get hashCode => Object.hash(super.hashCode, headerHeight);
}

class _PageLayoutDelegate extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    // no height limit, so a header with a Column takes only what it needs
    // instead of the whole page
    final header = layoutChild(_Slot.header, BoxConstraints.tightFor(width: size.width));
    layoutChild(_Slot.body, _BodyConstraints(size, header.height));
    positionChild(_Slot.body, Offset.zero);
    positionChild(_Slot.header, Offset.zero);
  }

  @override
  bool shouldRelayout(_PageLayoutDelegate oldDelegate) => false;
}
