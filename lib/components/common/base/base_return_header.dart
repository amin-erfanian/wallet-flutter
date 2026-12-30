// Port of components/common/base/base-return-header.vue (2.1).
// RTL row: a pill with [back arrow] [title-start] [title, ellipsised], which
// goes back as a whole, then the [append-corner actions] at the far end.
// With a returnPath: go back if possible, else replace with returnPath.
// Without one (custom pages), [onReturn] is called (emit('return')).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../glass_container.dart';
import '../scroll_fade.dart';
import 'base_icon.dart';

class BaseReturnHeader extends StatelessWidget {
  const BaseReturnHeader({
    super.key,
    required this.title,
    this.returnPath = '',
    this.headerColor,
    this.vertical = false,
    this.appendCorner,
    this.contentBelow,
    this.onReturn,
    this.titleStart,
    this.isSticky = true,
    this.hasShadow = true,
  });

  final String title;
  final String returnPath;

  /// The page's colour (--palette-surface by default): its content fades into
  /// it behind the header.
  final Color? headerColor;

  /// direction="vertical": the arrow points down (closes a slide-up page).
  final bool vertical;

  /// The actions slot (gap 3 between them); hidden when null.
  final Widget? appendCorner;
  final Widget? contentBelow;
  final VoidCallback? onReturn;

  /// The title-start slot, e.g. a contact's avatar before their name.
  final Widget? titleStart;

  /// Off inside a header that stays in place as a whole (e.g. with tabs),
  /// which then has the [ScrollFade].
  final bool isSticky;

  /// false on pages where nothing has a shadow (the wallets page).
  final bool hasShadow;

  void _returnTo(BuildContext context) {
    if (returnPath.isEmpty) {
      if (onReturn != null) {
        onReturn!();
      } else {
        Navigator.of(context).maybePop();
      }
      return;
    }
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(returnPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMaxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(4), space(5), space(4), space(3)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _box(context, p)),
                  if (appendCorner != null)
                    Padding(
                      padding: EdgeInsetsDirectional.only(start: space(3)),
                      child: IconTheme.merge(
                        data: IconThemeData(color: p.onSurface),
                        child: DefaultTextStyle.merge(style: TextStyle(color: p.onSurface), child: appendCorner!),
                      ),
                    ),
                ],
              ),
              ?contentBelow,
            ],
          ),
        ),
      ),
    );
    return isSticky ? ScrollFade(color: headerColor ?? p.surface, child: content) : content;
  }

  /// The arrow and the title: all of it goes back.
  Widget _box(BuildContext context, PoolatoColors p) => GestureDetector(
        key: const ValueKey('return-header-back'),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _returnTo(context),
        // the same surface as the round buttons on the other side
        child: GlassContainer(
          height: 40,
          padding: EdgeInsetsDirectional.only(start: space(2.5), end: space(4)),
          shadow: hasShadow ? kHeaderGlassShadow : const [],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: space(2),
            children: [
              Semantics(
                button: true,
                label: 'بازگشت',
                onTap: () => _returnTo(context),
                child: RotatedBox(
                  // rotate(90deg): the arrow points down
                  quarterTurns: vertical ? 1 : 0,
                  child: BaseIcon('back', size: 22, color: p.onSurface),
                ),
              ),
              ?titleStart,
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
                ),
              ),
            ],
          ),
        ),
      );
}
