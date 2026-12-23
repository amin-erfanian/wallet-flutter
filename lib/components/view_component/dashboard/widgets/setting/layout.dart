// Port of components/view-component/dashboard/widgets/setting/layout.vue: the
// frame of a widget's settings page (primary header with the title and a
// close button, scrolling content).
import 'package:flutter/material.dart';

import '../../../../../theme/poolato_colors.dart';
import '../../../../../theme/typography.dart';
import '../../../../common/base/base_icon.dart';

class WidgetSettingLayout extends StatelessWidget {
  const WidgetSettingLayout({super.key, this.title = 'تنظیمات ویجت', required this.onClose, required this.child});

  final String title;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const white = Color(0xFFFAFAFA);
    return Material(
      color: p.surface,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: p.primary,
            padding: EdgeInsets.all(space(3)),
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
                child: Row(
                  children: [
                    Expanded(child: Text(title, style: PoolatoTypography.titleSmall.copyWith(color: white))),
                    GestureDetector(
                      key: const ValueKey('widget-settings-close'),
                      onTap: onClose,
                      child: Padding(
                        padding: EdgeInsets.all(space(1)),
                        child: const BaseIcon('close', size: 20, color: white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: SingleChildScrollView(padding: EdgeInsets.all(space(4)), child: child),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
