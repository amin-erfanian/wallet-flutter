// Port of components/general/options.vue: a round "dots" trigger that opens a
// menu at its top corner (toward the left near the right edge), over a
// transparent overlay. An option with children opens them as a submenu;
// any other option closes the menu and is reported through [onOptionClick].
// The menu is a popup route, so the back button closes it (useBackLayer).
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

class OptionItem {
  const OptionItem({required this.key, required this.text, this.icon, this.children, this.disabled = false});

  final String key;
  final String text;
  final String? icon;
  final List<OptionItem>? children;

  /// shown but not available yet (dimmed, does nothing)
  final bool disabled;
}

class Options extends StatelessWidget {
  const Options({
    super.key,
    required this.options,
    required this.onOptionClick,
    this.size = 60,
    this.iconSize,
    this.triggerColor,
    this.iconColor,
    this.hasShadow = true,
  });

  final List<OptionItem> options;
  final ValueChanged<String> onOptionClick;
  final double size;
  final double? iconSize;

  /// Defaults to surface-container (the trigger's own background).
  final Color? triggerColor;
  final Color? iconColor;
  final bool hasShadow;

  // matches .options__list's min-width
  static const double menuMinWidth = 200;

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final key = await Navigator.of(context, rootNavigator: true).push(_OptionsRoute(
      anchor: rect,
      options: options,
      palette: context.palette,
      textDirection: Directionality.of(context),
    ));
    if (key != null) onOptionClick(key);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'options',
      child: GestureDetector(
        key: const ValueKey('options-trigger'),
        onTap: () => _open(context),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: triggerColor ?? p.surfaceContainer,
            boxShadow: hasShadow
                ? [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)]
                : null,
          ),
          child: BaseIcon('dots', size: iconSize, color: iconColor ?? p.textOnMain10),
        ),
      ),
    );
  }
}

class _OptionsRoute extends PopupRoute<String> {
  _OptionsRoute({required this.anchor, required this.options, required this.palette, required this.textDirection});

  final Rect anchor;
  final List<OptionItem> options;
  final PoolatoColors palette;
  final TextDirection textDirection;

  @override
  Color? get barrierColor => const Color(0x00000000);

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'dismiss';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    // Near the right edge, open toward the left so the menu stays on screen
    final openLeftward = anchor.left + Options.menuMinWidth > screenWidth;
    final curved = CurvedAnimation(parent: animation, curve: const Cubic(0.4, 0, 0.2, 1));

    return Directionality(
      textDirection: textDirection,
      child: Stack(
        children: [
          Positioned(
            top: anchor.top,
            left: openLeftward ? null : anchor.left,
            right: openLeftward ? screenWidth - anchor.right : null,
            child: FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: curved,
                alignment: openLeftward ? Alignment.topRight : Alignment.topLeft,
                child: _OptionsMenu(options: options, palette: palette),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionsMenu extends StatefulWidget {
  const _OptionsMenu({required this.options, required this.palette});

  final List<OptionItem> options;
  final PoolatoColors palette;

  @override
  State<_OptionsMenu> createState() => _OptionsMenuState();
}

class _OptionsMenuState extends State<_OptionsMenu> {
  String? _expandedKey;

  void _handleOptionClick(OptionItem option) {
    // shown but not available yet
    if (option.disabled) return;
    if (option.children != null) {
      setState(() => _expandedKey = _expandedKey == option.key ? null : option.key);
      return;
    }
    Navigator.of(context).pop(option.key);
  }

  Widget _item(OptionItem option, {bool isChild = false}) {
    final p = widget.palette;
    final expanded = _expandedKey == option.key;
    return GestureDetector(
      key: ValueKey('option-${option.key}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _handleOptionClick(option),
      child: Opacity(
        opacity: option.disabled ? 0.4 : 1,
        child: Container(
        color: isChild ? p.surfaceContainer : (expanded ? p['surface-container-high'] : null),
        padding: EdgeInsetsDirectional.fromSTEB(isChild ? space(8) : space(5), space(4), space(5), space(4)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(option.text, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
            if (option.icon != null) BaseIcon(option.icon!, size: 18, color: p.textOnMain10),
          ],
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Container(
      constraints: const BoxConstraints(minWidth: Options.menuMinWidth),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p['surface-container-low'],
        borderRadius: BorderRadius.circular(space(7)),
        boxShadow: const [BoxShadow(color: Color(0x26000000), offset: Offset(0, 2), blurRadius: 10)],
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in widget.options) ...[
              _item(option),
              if (option.children != null)
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.ease,
                  child: _expandedKey == option.key
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [for (final child in option.children!) _item(child, isChild: true)],
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
