// Port of base-expansion.vue: a header that expands content above/below it
// (height 0.3s ease). v-model -> expanded + onChanged; defaultExpansion=false
// means the header tap does not toggle (the parent controls it).
import 'package:flutter/material.dart';

import '../../../router/transitions.dart';

class BaseExpansion extends StatefulWidget {
  const BaseExpansion({
    super.key,
    required this.header,
    this.contentAbove,
    this.contentBelow,
    this.expanded,
    this.initiallyExpanded = false,
    this.onChanged,
    this.defaultExpansion = true,
  });

  final Widget header;
  final Widget? contentAbove;
  final Widget? contentBelow;

  /// Controlled value (v-model). When null the widget keeps its own state.
  final bool? expanded;
  final bool initiallyExpanded;
  final ValueChanged<bool>? onChanged;
  final bool defaultExpansion;

  @override
  State<BaseExpansion> createState() => _BaseExpansionState();
}

class _BaseExpansionState extends State<BaseExpansion> {
  late bool _expanded = widget.expanded ?? widget.initiallyExpanded;

  @override
  void didUpdateWidget(BaseExpansion old) {
    super.didUpdateWidget(old);
    if (widget.expanded != null) _expanded = widget.expanded!;
  }

  void _toggle() {
    if (!widget.defaultExpansion) {
      widget.onChanged?.call(_expanded);
      return;
    }
    setState(() => _expanded = !_expanded);
    widget.onChanged?.call(_expanded);
  }

  Widget _panel(Widget child) => AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: kCssEase,
        alignment: Alignment.topCenter,
        child: _expanded ? child : const SizedBox(width: double.infinity),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.contentAbove != null) _panel(widget.contentAbove!),
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: _toggle, child: widget.header),
        if (widget.contentBelow != null) _panel(widget.contentBelow!),
      ],
    );
  }
}
