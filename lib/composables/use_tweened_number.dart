// Port of composables/useTweenedNumber.composable.js: a number that counts
// from its old value to the new one whenever [value] changes, instead of
// jumping; whole numbers along the way (ease-out cubic, 500ms by default).
// Jumps straight there when the user asks for reduced motion.
import 'package:flutter/material.dart';

import '../utilities/js_values.dart';

class TweenedNumber extends StatefulWidget {
  const TweenedNumber({
    super.key,
    required this.value,
    required this.builder,
    this.duration = const Duration(milliseconds: 500),
  });

  final num value;
  final Widget Function(BuildContext context, num value) builder;
  final Duration duration;

  @override
  State<TweenedNumber> createState() => _TweenedNumberState();
}

class _TweenedNumberState extends State<TweenedNumber> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: widget.duration)
    ..addListener(_tick);
  late num _shown = _target(widget.value);
  num _from = 0;
  num _to = 0;

  static num _target(num v) => v.isNaN ? 0 : v;

  // ease-out: quick at first, settling into the new value
  static double _easeOutCubic(double t) => 1 - (1 - t) * (1 - t) * (1 - t);

  void _tick() {
    final progress = _controller.value;
    setState(() {
      _shown = progress >= 1 ? _to : jsRound(_from + (_to - _from) * _easeOutCubic(progress));
    });
  }

  @override
  void didUpdateWidget(TweenedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    final to = _target(widget.value);
    if (to == _target(oldWidget.value)) return;
    _controller.stop();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion || _shown == to) {
      _shown = to;
      return;
    }
    _from = _shown;
    _to = to;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shown);
}
