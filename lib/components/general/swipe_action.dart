// Port of components/general/swipe-action.vue: content that follows a
// horizontal swipe, capped at [actionWidth], over an action panel. A full
// swipe to the right (the panel on the left, [leftAction]) calls
// [onSwipeRight]; to the left (the panel on the right, [rightAction]) calls
// [onSwipeLeft]. The content always springs back (transform 0.2s).
// Mostly vertical moves are ignored, so the list still scrolls.
import 'package:flutter/material.dart';

class SwipeAction extends StatefulWidget {
  const SwipeAction({
    super.key,
    required this.child,
    this.leftDirection = true,
    this.rightDirection = true,
    this.actionWidth = 100,
    this.leftActionBackground = const Color(0xFFF1414C),
    this.rightActionBackground = const Color(0xFF53C5D5),
    this.leftAction,
    this.rightAction,
    this.onSwipeLeft,
    this.onSwipeRight,
    this.borderRadius,
  });

  final Widget child;

  /// Swiping to the left is allowed (shows [rightAction]).
  final bool leftDirection;

  /// Swiping to the right is allowed (shows [leftAction]).
  final bool rightDirection;
  final double actionWidth;
  final Color leftActionBackground;
  final Color rightActionBackground;
  final Widget? leftAction;
  final Widget? rightAction;
  final VoidCallback? onSwipeLeft;
  final VoidCallback? onSwipeRight;
  final BorderRadius? borderRadius;

  @override
  State<SwipeAction> createState() => _SwipeActionState();
}

class _SwipeActionState extends State<SwipeAction> {
  double _translateX = 0;
  Offset _start = Offset.zero;
  bool _isSwiping = false;
  bool _dragging = false;

  void _startSwipe(PointerDownEvent event) {
    _start = event.position;
    _isSwiping = true;
  }

  void _swipe(PointerMoveEvent event) {
    if (!_isSwiping) return;
    final deltaX = event.position.dx - _start.dx;
    final deltaY = event.position.dy - _start.dy;
    // Ignore vertical swipes (prevent scrolling)
    if (deltaY.abs() > deltaX.abs()) return;
    if ((widget.leftDirection && deltaX < 0) || (widget.rightDirection && deltaX > 0)) {
      setState(() {
        _dragging = true;
        _translateX = deltaX.clamp(-widget.actionWidth, widget.actionWidth);
      });
    }
  }

  void _endSwipe([PointerEvent? _]) {
    if (!_isSwiping) return;
    final translateX = _translateX;
    setState(() {
      _translateX = 0;
      _isSwiping = false;
      _dragging = false;
    });
    // Trigger swipe action if the element is swiped fully to the action width
    if (translateX >= widget.actionWidth) {
      widget.onSwipeRight?.call();
    } else if (translateX <= -widget.actionWidth) {
      widget.onSwipeLeft?.call();
    }
  }

  Widget _action(Color color, Widget? child) => Container(
        width: widget.actionWidth,
        alignment: Alignment.center,
        color: color,
        child: DefaultTextStyle.merge(style: const TextStyle(color: Color(0xFFFFFFFF)), child: child ?? const SizedBox()),
      );

  @override
  Widget build(BuildContext context) {
    final showLeft = widget.rightDirection && _isSwiping && _translateX > 0;
    final showRight = widget.leftDirection && _isSwiping && _translateX < 0;

    final content = Listener(
      onPointerDown: _startSwipe,
      onPointerMove: _swipe,
      onPointerUp: _endSwipe,
      onPointerCancel: _endSwipe,
      // a horizontal drag recognizer keeps the move from turning into taps
      child: GestureDetector(
        onHorizontalDragStart: (widget.leftDirection || widget.rightDirection) ? (_) {} : null,
        child: Stack(
          children: [
            if (showLeft)
              Positioned(left: 0, top: 0, bottom: 0, child: _action(widget.rightActionBackground, widget.leftAction)),
            if (showRight)
              Positioned(right: 0, top: 0, bottom: 0, child: _action(widget.leftActionBackground, widget.rightAction)),
            AnimatedContainer(
              duration: _dragging ? Duration.zero : const Duration(milliseconds: 200),
              curve: Curves.ease,
              transform: Matrix4.translationValues(_translateX, 0, 0),
              child: widget.child,
            ),
          ],
        ),
      ),
    );

    return ClipRRect(borderRadius: widget.borderRadius ?? BorderRadius.zero, child: content);
  }
}
