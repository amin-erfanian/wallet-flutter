// Port of components/common/base/base-return-header.vue (1.25 redesign).
// RTL row: [round back button] [title-start] [title, ellipsised] [append-corner actions].
// With a returnPath: go back if possible, else replace with returnPath.
// Without one (custom pages), [onReturn] is called (emit('return')).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'base_header_button.dart';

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
  });

  final String title;
  final String returnPath;

  /// Defaults to --palette-surface: the same colour as the page, so the
  /// header does not stand out.
  final Color? headerColor;

  /// direction="vertical": the arrow points down (closes a slide-up page).
  final bool vertical;

  /// The actions slot (gap 3 between them); hidden when null.
  final Widget? appendCorner;
  final Widget? contentBelow;
  final VoidCallback? onReturn;

  /// The title-start slot, e.g. a contact's avatar before their name.
  final Widget? titleStart;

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
    return Container(
      width: double.infinity,
      color: headerColor ?? p.surface,
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMaxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(4), space(5), space(4), space(3)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  BaseHeaderButton(
                    key: const ValueKey('return-header-back'),
                    icon: 'arrow-right',
                    label: 'بازگشت',
                    // rotate(90deg): the arrow points down
                    iconQuarterTurns: vertical ? 1 : 0,
                    onPressed: () => _returnTo(context),
                  ),
                  SizedBox(width: space(3)),
                  if (titleStart != null) ...[titleStart!, SizedBox(width: space(3))],
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
                    ),
                  ),
                  if (appendCorner != null) ...[
                    SizedBox(width: space(3)),
                    IconTheme.merge(
                      data: IconThemeData(color: p.onSurface),
                      child: DefaultTextStyle.merge(style: TextStyle(color: p.onSurface), child: appendCorner!),
                    ),
                  ],
                ],
              ),
              ?contentBelow,
            ],
          ),
        ),
      ),
    );
  }
}
