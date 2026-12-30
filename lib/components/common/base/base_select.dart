// Port of components/common/base/base-select.vue: a dropdown that opens
// below the field, on top of the content after it (position: absolute).
// - field: transparent, radius 2x, padding space() space(2), text-on-main-10,
//   arrow-right 16px rotated 90° (down), -90° (up) when open, 0.3s ease;
// - options: surface background, bottom radius 2x, text-on-main-30, each
//   padding space(3) space(4) with a border-10 divider; fade + translateY(-10px)
//   0.3s ease-out; box-shadow 0 2px 4px background-shadow;
// - v-click-outside: tapping anywhere else closes it.
// v-model (the option object) → [value] + [onChanged].
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'base_icon.dart';

class BaseSelectOption<T> {
  const BaseSelectOption({required this.name, required this.value});

  final String name;
  final T value;
}

class BaseSelect<T> extends StatefulWidget {
  const BaseSelect({
    super.key,
    required this.options,
    this.value,
    this.onChanged,
    this.label = 'انتخاب کنید',
    this.textStyle,
  });

  final List<BaseSelectOption<T>> options;
  final BaseSelectOption<T>? value;
  final ValueChanged<BaseSelectOption<T>>? onChanged;
  final String label;
  final TextStyle? textStyle;

  @override
  State<BaseSelect<T>> createState() => _BaseSelectState<T>();
}

class _BaseSelectState<T> extends State<BaseSelect<T>>
    with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  bool _open = false;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _setOpen(bool open) {
    if (open == _open) return;
    setState(() => _open = open);
    if (open) {
      _portal.show();
      _anim.forward();
    } else {
      _anim.reverse().whenComplete(() {
        if (!_open && mounted) _portal.hide();
      });
    }
  }

  void _select(BaseSelectOption<T> option) {
    widget.onChanged?.call(option);
    _setOpen(false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = (widget.textStyle ?? DefaultTextStyle.of(context).style);

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => _options(context, palette, style),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _setOpen(!_open),
          child: Container(
            padding: EdgeInsets.symmetric(
                vertical: space(1), horizontal: space(2)),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.r2x),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    widget.value?.name ?? widget.label,
                    style: style.copyWith(color: palette.textOnMain10),
                  ),
                ),
                SizedBox(width: space(1)),
                AnimatedRotation(
                  turns: _open ? -0.25 : 0.25,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.ease,
                  child: BaseIcon('arrow-right',
                      size: 16, color: palette.textOnMain10),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _options(
      BuildContext context, PoolatoColors palette, TextStyle style) {
    final box = this.context.findRenderObject() as RenderBox?;
    final width = box?.size.width ?? 0;
    final height = box?.size.height ?? 0;
    final curved = CurvedAnimation(parent: _anim, curve: Curves.easeOut);

    return Stack(
      children: [
        // v-click-outside
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              // A tap on the field itself is handled by its own toggle.
              final field = this.context.findRenderObject() as RenderBox?;
              if (field != null &&
                  (field.localToGlobal(Offset.zero) & field.size)
                      .contains(e.position)) {
                return;
              }
              _setOpen(false);
            },
          ),
        ),
        // As large as the menu: the follower puts its own corner under the
        // field's, so filling the screen would shift an RTL menu out of it
        Positioned(
          left: 0,
          top: 0,
          width: width,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: Offset(0, height),
            child: Directionality(
              textDirection: Directionality.of(this.context),
              child: SizedBox(
                width: width,
                child: AnimatedBuilder(
                  animation: curved,
                  builder: (context, child) => Opacity(
                    opacity: curved.value,
                    child: Transform.translate(
                      offset: Offset(0, -10 * (1 - curved.value)),
                      child: child,
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(Radii.r2x)),
                        boxShadow: [
                          BoxShadow(
                            offset: const Offset(0, 2),
                            blurRadius: 4,
                            color: palette['background-shadow'],
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < widget.options.length; i++)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _select(widget.options[i]),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                    vertical: space(3), horizontal: space(4)),
                                decoration: i < widget.options.length - 1
                                    ? BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                              color: palette.border10),
                                        ),
                                      )
                                    : null,
                                child: Text(
                                  widget.options[i].name,
                                  style: style.copyWith(
                                      color: palette.textOnMain30),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
