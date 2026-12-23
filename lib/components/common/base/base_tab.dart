// Port of components/common/base/base-tab.vue: equal tabs on a muted strip,
// the active one on a secondary pill that slides (right, 0.3s ease-in-out),
// then the content (the `content` slot, fading between tabs).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class BaseTab extends StatelessWidget {
  const BaseTab({super.key, required this.tabs, required this.index, required this.onChanged, required this.content});

  final List<String> tabs;
  final int index;
  final ValueChanged<int> onChanged;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tabs.length > 1)
          ClipRRect(
            borderRadius: BorderRadius.circular(space(2)),
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              color: p['text-on-minor-40'],
              child: LayoutBuilder(builder: (context, constraints) {
                final tabWidth = constraints.maxWidth / tabs.length;
                return Stack(
                  children: [
                    AnimatedPositionedDirectional(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      top: 0,
                      bottom: 0,
                      start: tabWidth * index,
                      width: tabWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: p.secondary, borderRadius: BorderRadius.circular(space(2))),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Expanded(
                            child: GestureDetector(
                              key: ValueKey('tab-$i'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onChanged(i),
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 300),
                                style: TextStyle(
                                  fontFamily: kFontFamily,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  height: 2,
                                  color: i == index ? const Color(0xFFFFFFFF) : p.textOnMain10,
                                ),
                                child: Text(tabs[i], textAlign: TextAlign.center),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              }),
            ),
          ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: KeyedSubtree(key: ValueKey(index), child: content),
        ),
      ],
    );
  }
}
