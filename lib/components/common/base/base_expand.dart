// Port of components/common/base/base-expand.vue: content that opens and
// closes smoothly (0.25s ease) instead of popping in.
import 'package:flutter/material.dart';

import '../../../router/transitions.dart' show kCssEase;

class BaseExpand extends StatefulWidget {
  const BaseExpand({super.key, required this.isOpen, required this.builder, this.gap = 0});

  final bool isOpen;

  /// The content, only built while it's open; it closes as it last was.
  final Widget Function() builder;

  /// The space above, which opens with the content (see [columnWithGaps]).
  final double gap;

  @override
  State<BaseExpand> createState() => _BaseExpandState();
}

class _BaseExpandState extends State<BaseExpand> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    value: widget.isOpen ? 1 : 0,
  )..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) setState(() => _content = null);
    });
  late final CurvedAnimation _curve = CurvedAnimation(parent: _controller, curve: kCssEase);

  Widget? _content;

  @override
  void didUpdateWidget(BaseExpand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen == widget.isOpen) return;
    widget.isOpen ? _controller.forward() : _controller.reverse();
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isOpen) _content = widget.builder();
    final content = _content;
    if (content == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) => ClipRect(
        // only while moving, so nothing drawn over the edges is cut off after
        clipBehavior: _controller.isCompleted ? Clip.none : Clip.hardEdge,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: _curve.value,
          child: Opacity(opacity: _curve.value, child: child),
        ),
      ),
      child: IgnorePointer(
        ignoring: !widget.isOpen,
        child: Padding(padding: EdgeInsets.only(top: widget.gap), child: content),
      ),
    );
  }
}

/// A stretched column with [gap] between its children; a [BaseExpand]'s gap
/// opens and closes with it.
Widget columnWithGaps(double gap, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in children.indexed)
          if (child is BaseExpand)
            BaseExpand(key: child.key, isOpen: child.isOpen, builder: child.builder, gap: i > 0 ? gap : 0)
          else ...[
            if (i > 0) SizedBox(height: gap),
            child,
          ],
      ],
    );
