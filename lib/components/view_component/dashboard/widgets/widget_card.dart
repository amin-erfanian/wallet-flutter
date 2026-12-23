// Port of components/view-component/dashboard/widgets/widget-card.vue: the
// frame of every dashboard widget. A title (or [titleWidget]) with the dots
// that open the widget's actions, the content, and an optional footer link.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../common/base/base_icon.dart';

class WidgetCard extends StatelessWidget {
  const WidgetCard({
    super.key,
    required this.widgetKey,
    required this.child,
    this.title = '',
    this.titleWidget,
    this.routeLabel = '',
    this.routeName = '',
    this.routeQuery,
    this.onOpenActions,
  });

  final String widgetKey;
  final Widget child;
  final String title;

  /// the title slot
  final Widget? titleWidget;
  final String routeLabel;
  final String routeName;
  final Map<String, String>? routeQuery;

  /// actions:open (the dots), with [widgetKey]
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r4x)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.only(bottom: space(2)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
            child: Row(
              children: [
                Expanded(
                  child: titleWidget ??
                      Text(title, style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10)),
                ),
                Semantics(
                  button: true,
                  label: 'ویرایش ویجت',
                  child: GestureDetector(
                    key: ValueKey('widget-options-$widgetKey'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onOpenActions?.call(widgetKey),
                    child: BaseIcon('dots', width: 22, color: p['text-on-minor-30']),
                  ),
                ),
              ],
            ),
          ),
          child,
          if (routeLabel.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: space(2)),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: GestureDetector(
                  key: ValueKey('widget-link-$widgetKey'),
                  onTap: () => context.pushNamed(routeName, queryParameters: routeQuery ?? const {}),
                  child: Text(
                    routeLabel,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 12, letterSpacing: -0.75, color: p.textOnMain30),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The empty state the widgets share (.no-content): a muted icon and a line.
class WidgetNoContent extends StatelessWidget {
  const WidgetNoContent({super.key, required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(2)),
      child: Column(
        children: [
          SizedBox(width: 48, height: 48, child: Center(child: BaseIcon(icon, size: 36, color: p.border10))),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 12, color: p.textOnMain30)),
        ],
      ),
    );
  }
}
