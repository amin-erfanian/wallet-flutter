// Port of components/common/base/base-return-header.vue.
// RTL row: [append-corner] [title] [return arrow on the left].
// With a returnPath: go back if possible, else replace with returnPath.
// Without one (custom pages), [onReturn] is called (emit('return')).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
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
  });

  final String title;
  final String returnPath;

  /// Defaults to --palette-primary.
  final Color? headerColor;

  /// direction="vertical": the arrow points down (closes a slide-up page).
  final bool vertical;
  final Widget? appendCorner;
  final Widget? contentBelow;
  final VoidCallback? onReturn;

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
      decoration: BoxDecoration(
        color: headerColor ?? p.primary,
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMaxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(3), space(4), space(3), space(3)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: appendCorner ?? const SizedBox())),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: kFontFamily, fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFFFAFAFA)),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        onTap: () => _returnTo(context),
                        child: RotatedBox(
                          quarterTurns: vertical ? -1 : 0,
                          child: const BaseIcon('arrow-left', size: 32, color: Color(0xFFFAFAFA)),
                        ),
                      ),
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
  }
}
