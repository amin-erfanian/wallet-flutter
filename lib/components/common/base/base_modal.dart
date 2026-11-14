// Port of components/common/base/base-modal.vue as an imperative dialog route.
// Overlay #00000080 fades in; the dialog scales 1.1 -> 1 (0.3s ease-in-out).
// persistent: no backdrop/back dismissal. Header/footer slots -> title/footer.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class BaseModalRoute<T> extends PopupRoute<T> {
  BaseModalRoute({
    required this.builder,
    this.title,
    this.footer,
    this.width = 450,
    this.contentWithPadding = true,
    this.persistent = false,
    super.settings,
  });

  final WidgetBuilder builder;
  final Widget? title;
  final Widget? footer;
  final double width;
  final bool contentWithPadding;
  final bool persistent;

  @override
  Color? get barrierColor => const Color(0x80000000);
  @override
  bool get barrierDismissible => !persistent;
  @override
  String? get barrierLabel => 'dismiss';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final p = context.palette;
    final screen = MediaQuery.of(context).size;
    return PopScope(
      canPop: !persistent,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: Padding(
            padding: EdgeInsets.all(space(6)),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width, maxHeight: screen.height * 0.8),
              child: Material(
                color: p.surfaceContainer,
                borderRadius: BorderRadius.circular(Radii.r5x),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null)
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(space(3)),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.containerBackground))),
                        child: DefaultTextStyle.merge(
                          style: PoolatoTypography.titleMedium.copyWith(color: p.textOnMain20),
                          child: title!,
                        ),
                      ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: contentWithPadding ? EdgeInsets.symmetric(vertical: space(6), horizontal: space(5)) : EdgeInsets.zero,
                        child: DefaultTextStyle.merge(
                          style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain20),
                          child: Builder(builder: builder),
                        ),
                      ),
                    ),
                    if (footer != null)
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(space(3)),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.containerBackground))),
                        child: footer!,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeInOut);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(scale: Tween(begin: 1.1, end: 1.0).animate(curved), child: child),
    );
  }
}

Future<T?> showBaseModal<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Widget? title,
  Widget? footer,
  double width = 450,
  bool contentWithPadding = true,
  bool persistent = false,
}) =>
    Navigator.of(context, rootNavigator: true).push(BaseModalRoute<T>(
      builder: builder,
      title: title,
      footer: footer,
      width: width,
      contentWithPadding: contentWithPadding,
      persistent: persistent,
    ));
