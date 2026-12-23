// Port of views/dashboard/dashboard-settings-view.vue: the active widgets
// (drag by the handle to reorder, minus to remove) and the other widgets
// (plus to add, at the end). Every change is saved to the user store.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_return_header.dart';
import '../../constants/widgets.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class DashboardSettingsView extends ConsumerWidget {
  const DashboardSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final widgets = [
      for (final w in ref.watch(userProvider).data['widgets'] as List? ?? const []) Map<String, dynamic>.from(w as Map),
    ];
    final activeKeys = {for (final w in widgets) w['key']};
    final libraryWidgets = [for (final w in WIDGETS) if (!activeKeys.contains(w['key'])) Map<String, dynamic>.from(w)];

    void save(List<Map<String, dynamic>> next) => ref.read(userProvider.notifier).patch({'widgets': next});

    Widget title(String text) => Padding(
          padding: EdgeInsets.only(bottom: space(4)),
          child: Text(text, style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10)),
        );

    Widget card({required Key key, required Widget button, required String name, Widget? trailing}) => Container(
          key: key,
          margin: EdgeInsets.only(bottom: space(3)),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [BoxShadow(color: Color(0x0D000000), offset: Offset(0, 2), blurRadius: 4)],
          ),
          child: Row(
            children: [
              button,
              SizedBox(width: space(2)),
              Expanded(child: Text(name, style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10))),
              ?trailing,
            ],
          ),
        );

    Widget roundButton(String key, String icon, Color background, Color color, VoidCallback onTap) => GestureDetector(
          key: ValueKey(key),
          onTap: onTap,
          child: Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: background),
            child: BaseIcon(icon, size: 12, color: color),
          ),
        );

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'تنظیمات ویجت‌ها', returnPath: '/'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                      sliver: SliverToBoxAdapter(child: title('ویجت‌های فعال')),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      sliver: SliverToBoxAdapter(
                        child: ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          buildDefaultDragHandles: false,
                          itemCount: widgets.length,
                          onReorderItem: (oldIndex, newIndex) {
                            final next = [...widgets];
                            final moved = next.removeAt(oldIndex);
                            next.insert(newIndex, moved);
                            save(next);
                          },
                          proxyDecorator: (child, index, animation) =>
                              Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
                          itemBuilder: (context, index) {
                            final widget = widgets[index];
                            return card(
                              key: ValueKey('active-${widget['key']}'),
                              button: roundButton('widget-remove-${widget['key']}', 'minus', p['error-shade'],
                                  const Color(0xFFDD3F33), () => save([for (final w in widgets) if (w['key'] != widget['key']) w])),
                              name: '${widget['name']}',
                              trailing: ReorderableDragStartListener(
                                index: index,
                                child: BaseIcon('drag', size: 24, color: p.textOnMain10),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 32 - 12, 24, 0),
                      sliver: SliverToBoxAdapter(child: title('سایر ویجت‌ها')),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      sliver: SliverList.list(
                        children: [
                          for (final widget in libraryWidgets)
                            card(
                              key: ValueKey('library-${widget['key']}'),
                              button: roundButton('widget-add-${widget['key']}', 'add', p['success-shade'],
                                  const Color(0xFF1F9141), () => save([...widgets, widget])),
                              name: '${widget['name']}',
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
