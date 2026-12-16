// Route animations ported from the Vue CSS transitions.
// - FadeTransitionPage: App.vue route `fade` (0.2s ease)
// - SlidePage: in-page `slide` (translateX 100% -> 0, cubic-bezier(.54,.35,.29,.99))
// - SlideUpPage: tools -> profile `slide-up` (translateY 100% -> 0)
// - BottomSheetPage: base-bottom-sheet.vue (scrim fade 0.3s ease + sheet slide 0.3s ease-in-out)
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../components/common/base/base_bottom_sheet.dart';

/// cubic-bezier(0.54, 0.35, 0.29, 0.99) used by every slide in the Vue app.
const Curve kPoolatoSlideCurve = Cubic(0.54, 0.35, 0.29, 0.99);

/// CSS `ease`.
const Curve kCssEase = Cubic(0.25, 0.1, 0.25, 1.0);

class FadeTransitionPage<T> extends CustomTransitionPage<T> {
  FadeTransitionPage({required super.child, super.key, super.name, super.arguments})
      : super(
          transitionDuration: const Duration(milliseconds: 200),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          transitionsBuilder: (context, animation, secondary, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: kCssEase),
            child: child,
          ),
        );
}

class SlidePage<T> extends CustomTransitionPage<T> {
  /// [durationMs] is 400 for most pages and 300 for dashboard pages.
  SlidePage({required super.child, super.key, super.name, super.arguments, int durationMs = 400})
      : super(
          opaque: false,
          transitionDuration: Duration(milliseconds: durationMs),
          reverseTransitionDuration: Duration(milliseconds: durationMs),
          transitionsBuilder: (context, animation, secondary, child) => SlideTransition(
            // Physical right in both LTR and RTL, like CSS translateX(100%).
            position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                .animate(CurvedAnimation(parent: animation, curve: kPoolatoSlideCurve)),
            child: child,
          ),
        );
}

class SlideUpPage<T> extends CustomTransitionPage<T> {
  SlideUpPage({required super.child, super.key, super.name, super.arguments})
      : super(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          transitionsBuilder: (context, animation, secondary, child) => SlideTransition(
            position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                .animate(CurvedAnimation(parent: animation, curve: kPoolatoSlideCurve)),
            child: child,
          ),
        );
}

/// A go_router page that shows its child as a Poolato bottom sheet.
class BottomSheetPage<T> extends Page<T> {
  const BottomSheetPage({
    required this.child,
    this.size = const SheetSize.content(),
    this.title,
    this.isRounded = true,
    this.hasHandle = true,
    this.mutedHandle = false,
    this.dismissible = true,
    this.swipeToDismiss = true,
    this.backgroundColor,
    super.key,
    super.name,
    super.arguments,
  });

  final Widget child;
  final SheetSize size;
  final String? title;
  final bool isRounded;
  final bool hasHandle;
  final bool mutedHandle;
  final bool dismissible;
  final bool swipeToDismiss;

  /// Replaces the sheet's surface color, safe-area strip included.
  final Color? backgroundColor;

  @override
  Route<T> createRoute(BuildContext context) => PoolatoSheetRoute<T>(
        settings: this,
        builder: (_) => child,
        size: size,
        title: title,
        isRounded: isRounded,
        hasHandle: hasHandle,
        mutedHandle: mutedHandle,
        dismissible: dismissible,
        swipeToDismiss: swipeToDismiss,
        backgroundColor: backgroundColor,
      );
}
