// Port of components/common/base/base-bottom-sheet.vue as a Navigator route.
// Same look (primary header, handle, rounded top, max width 480) and the same
// drag-to-dismiss thresholds the CSS scroll-snap version had:
//   full sheet: dragged >= 45% of the screen,
//   percentage sheet (and content sheets >= 50%): dragged >= 40%,
//   content sheet < 50%: dragged >= 4%.
// Otherwise it snaps back. A fast fling down also dismisses (like scroll momentum).
// swipeToDismiss: false pins the sheet in place (it can't be dragged), for
// sheets closed by their own button; the scrim and back still close it.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'base_icon.dart';

/// initialSheetSize: 'content' | 'full' | 50..100
class SheetSize {
  const SheetSize.content() : percent = null, full = false;
  const SheetSize.full() : percent = null, full = true;
  const SheetSize.percent(int this.percent)
      : assert(percent > 49 && percent <= 100),
        full = false;

  final int? percent;
  final bool full;
  bool get isContent => !full && percent == null;
}

class PoolatoSheetRoute<T> extends PopupRoute<T> {
  PoolatoSheetRoute({
    required this.builder,
    super.settings,
    this.size = const SheetSize.content(),
    this.title,
    this.isRounded = true,
    this.hasHandle = true,
    this.mutedHandle = false,
    this.dismissible = true,
    this.swipeToDismiss = true,
    this.backgroundColor,
  });

  final WidgetBuilder builder;
  final SheetSize size;
  final String? title;
  final bool isRounded;
  final bool hasHandle;
  final bool mutedHandle;
  final bool dismissible;

  /// false pins the sheet in place, for sheets closed by their own button.
  final bool swipeToDismiss;

  /// Replaces the sheet's surface color, safe-area strip included.
  final Color? backgroundColor;

  @override
  Color? get barrierColor => const Color(0x80000000);

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => 'dismiss';

  // CSS `ease` for the scrim opacity.
  @override
  Curve get barrierCurve => const Cubic(0.25, 0.1, 0.25, 1.0);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondary) {
    return _SheetFrame(route: this, child: Builder(builder: builder));
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero)
          .animate(CurvedAnimation(parent: animation, curve: Curves.easeInOut)),
      child: child,
    );
  }
}

/// Imperative helper, for sheets that are not go_router routes.
Future<T?> showPoolatoSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  SheetSize size = const SheetSize.content(),
  String? title,
  bool isRounded = true,
  bool hasHandle = true,
  bool mutedHandle = false,
  bool dismissible = true,
  bool swipeToDismiss = true,
  Color? backgroundColor,
}) {
  return Navigator.of(context, rootNavigator: true).push(PoolatoSheetRoute<T>(
    builder: builder,
    size: size,
    title: title,
    isRounded: isRounded,
    hasHandle: hasHandle,
    mutedHandle: mutedHandle,
    dismissible: dismissible,
    swipeToDismiss: swipeToDismiss,
    backgroundColor: backgroundColor,
  ));
}

class _SheetFrame extends StatefulWidget {
  const _SheetFrame({required this.route, required this.child});
  final PoolatoSheetRoute route;
  final Widget child;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> with SingleTickerProviderStateMixin {
  double _drag = 0;
  late final AnimationController _snap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  )..addListener(() => setState(() => _drag = _snapTween.evaluate(_snap)));
  Tween<double> _snapTween = Tween(begin: 0, end: 0);
  final GlobalKey _sheetKey = GlobalKey();

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  double _dismissFraction(double screenHeight) {
    final size = widget.route.size;
    if (size.full) return 0.45;
    if (size.percent != null) return 0.40;
    final sheetHeight = _sheetKey.currentContext?.size?.height ?? 0;
    return sheetHeight / screenHeight < 0.5 ? 0.04 : 0.40;
  }

  bool get _canDrag => widget.route.dismissible && widget.route.swipeToDismiss;

  void _onDragUpdate(double dy) {
    if (!_canDrag) return;
    _snap.stop();
    setState(() => _drag = (_drag + dy).clamp(0, double.infinity));
  }

  void _onDragEnd(double velocity, double screenHeight) {
    if (!_canDrag) return;
    final dismiss = velocity > 700 || _drag / screenHeight >= _dismissFraction(screenHeight);
    if (dismiss) {
      Navigator.of(context).maybePop();
      return;
    }
    _snapTween = Tween(begin: _drag, end: 0);
    _snap.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final colors = context.palette;
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    final available = screenHeight - media.padding.top;

    double? height;
    if (route.size.full) height = available;
    if (route.size.percent != null) height = screenHeight * route.size.percent! / 100;
    if (height != null && height > available) height = available;

    final radius = route.isRounded
        ? const BorderRadius.vertical(top: Radius.circular(Radii.r4x))
        : BorderRadius.zero;

    Widget sheet = Material(
      key: _sheetKey,
      color: route.backgroundColor ?? colors.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // padding-bottom: var(--safe-area-bottom): keeps the sheet's buttons
          // above the navigation bar; the background still fills behind it
          Padding(
            padding: EdgeInsets.only(bottom: media.viewPadding.bottom),
            child: Column(
            mainAxisSize: height == null ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (route.title != null) _Header(title: route.title!),
              if (height == null)
                Flexible(child: _dragAware(widget.child, screenHeight))
              else
                Expanded(child: _dragAware(widget.child, screenHeight)),
            ],
          ),
          ),
          if (route.hasHandle)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: route.mutedHandle ? colors.textOnMain30 : const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    sheet = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: kMaxWidth, maxHeight: available),
      child: SizedBox(height: height, child: sheet),
    );

    return Align(
      alignment: Alignment.bottomCenter,
      child: Transform.translate(
        offset: Offset(0, _drag),
        child: GestureDetector(
          onVerticalDragUpdate: (d) => _onDragUpdate(d.delta.dy),
          onVerticalDragEnd: (d) => _onDragEnd(d.velocity.pixelsPerSecond.dy, screenHeight),
          child: sheet,
        ),
      ),
    );
  }

  /// Pulling down while the inner list is at its top drags the sheet.
  Widget _dragAware(Widget child, double screenHeight) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis != Axis.vertical) return false;
        if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
          _onDragUpdate(-n.overscroll);
        } else if (n is ScrollUpdateNotification && _drag > 0 && n.dragDetails != null) {
          _onDragUpdate(n.scrollDelta ?? 0);
        } else if (n is ScrollEndNotification && _drag > 0) {
          _onDragEnd(n.dragDetails?.velocity.pixelsPerSecond.dy ?? 0, screenHeight);
        }
        return false;
      },
      child: child,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      color: context.palette.primary,
      padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(8)),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: PoolatoTypography.titleSmall.copyWith(color: const Color(0xFFFAFAFA))),
          ),
          SizedBox(width: space(4)),
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: const SizedBox(
              width: 32,
              height: 32,
              child: Center(child: BaseIcon('close-circle', size: 24, color: Color(0xFFFAFAFA))),
            ),
          ),
        ],
      ),
    );
  }
}
