// Port of components/common/base/base-tab-switcher.vue: a segmented control.
// The selected tab's background (surface-container) slides under the active
// tab (0.25s ease), not on the first placement.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

typedef TabItem = ({String key, String label});

const Curve _ease = Cubic(0.25, 0.1, 0.25, 1.0);

class BaseTabSwitcher extends StatelessWidget {
  const BaseTabSwitcher({super.key, required this.tabs, required this.value, required this.onChanged, this.tabHeight, this.backgroundColor});

  /// Overrides the track colour (surface-container-lowest).
  final Color? backgroundColor;

  final List<TabItem> tabs;
  final String value;
  final ValueChanged<String> onChanged;

  /// A fixed tab height with no vertical padding (resource-bottom-sheet's
  /// compact 32px tabs in a 40px switcher).
  final double? tabHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final gap = space(2);
    final index = tabs.indexWhere((t) => t.key == value);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: backgroundColor ?? p.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(Radii.r3x),
      ),
      child: Stack(
          children: [
            // only the indicator needs the width: a LayoutBuilder around the
            // tabs has no intrinsic height, which SliverFillRemaining asks for
            if (index >= 0)
              Positioned.fill(
                child: LayoutBuilder(builder: (context, constraints) {
                  // equal tabs (flex: 1) with gaps between them
                  final tabWidth = (constraints.maxWidth - gap * (tabs.length - 1)) / tabs.length;
                  final start = index * (tabWidth + gap);
                  final isRtl = Directionality.of(context) == TextDirection.rtl;
                  return Stack(
                    children: [
                      _Indicator(
                        left: isRtl ? constraints.maxWidth - start - tabWidth : start,
                        width: tabWidth,
                        color: p.surfaceContainer,
                      ),
                    ],
                  );
                }),
              ),
            Row(
              children: [
                for (var i = 0; i < tabs.length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  Expanded(
                    child: Semantics(
                      selected: tabs[i].key == value,
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onChanged(tabs[i].key),
                        child: Container(
                          height: tabHeight,
                          alignment: tabHeight == null ? null : Alignment.center,
                          padding: tabHeight == null
                              ? EdgeInsets.all(space(2))
                              : EdgeInsets.symmetric(horizontal: space(2)),
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 250),
                            curve: _ease,
                            style: PoolatoTypography.vLabelMedium.copyWith(
                              color: tabs[i].key == value ? p.onSurface : p.onSurfaceVariantLow,
                            ),
                            child: Text(tabs[i].label, textAlign: TextAlign.center),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
    );
  }
}

/// No slide for the first placement, only for switching afterwards.
class _Indicator extends StatefulWidget {
  const _Indicator({required this.left, required this.width, required this.color});
  final double left;
  final double width;
  final Color color;

  @override
  State<_Indicator> createState() => _IndicatorState();
}

class _IndicatorState extends State<_Indicator> {
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _placed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedPositioned(
      duration: _placed ? const Duration(milliseconds: 250) : Duration.zero,
      curve: _ease,
      top: 0,
      bottom: 0,
      left: widget.left,
      width: widget.width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(Radii.r2x),
        ),
      ),
    );
  }
}
