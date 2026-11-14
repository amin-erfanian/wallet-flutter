// Ports of components/general/action-bottom-sheet.vue and
// components/shared/alter-bottom-action.vue (iOS-style action sheets).
// Overlay #00000080 fades, the sheet slides up (0.3s ease-in-out).
// Imperative: the future completes with the chosen item's `emit` (or null).
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class ActionSheetItem {
  const ActionSheetItem({required this.label, required this.emit, this.color});
  final String label;
  final String emit;
  final Color? color;
}

class _ActionSheetRoute extends PopupRoute<String> {
  _ActionSheetRoute({required this.title, required this.items});
  final String title;
  final List<ActionSheetItem> items;

  @override
  Color? get barrierColor => const Color(0x80000000);
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'dismiss';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> s) {
    final p = context.palette;
    final bottom = MediaQuery.of(context).padding.bottom;

    Widget item(String label, {Color? color, VoidCallback? onTap, bool header = false, bool divider = true}) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: header ? EdgeInsets.all(space(3)) : EdgeInsets.symmetric(vertical: space(5), horizontal: space(2)),
          decoration: BoxDecoration(border: divider ? Border(bottom: BorderSide(color: p.border10)) : null),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: (header ? PoolatoTypography.bodySmall : PoolatoTypography.labelMedium)
                .copyWith(color: color ?? p.textOnMain30),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: kMaxWidth, maxHeight: MediaQuery.of(context).size.height * 0.95),
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(2), 0, space(2), space(8) + bottom),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          item(title, header: true),
                          for (var i = 0; i < items.length; i++)
                            item(
                              items[i].label,
                              color: items[i].color,
                              divider: i < items.length - 1,
                              onTap: () => Navigator.of(context).pop(items[i].emit),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(height: space(2)),
                Container(
                  decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
                  child: item('بیخیال', divider: false, onTap: () => Navigator.of(context).pop()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> s, Widget child) =>
      SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: Curves.easeInOut)),
        child: child,
      );
}

/// action-bottom-sheet.vue
Future<String?> showActionBottomSheet(BuildContext context, {required String title, required List<ActionSheetItem> items}) =>
    Navigator.of(context, rootNavigator: true).push(_ActionSheetRoute(title: title, items: items));

/// alter-bottom-action.vue: completes with 'edit' or 'delete' (or null).
Future<String?> showAlterBottomAction(
  BuildContext context, {
  required String title,
  String editTitle = 'ویرایش',
  String deleteTitle = 'حذف',
  bool showEdit = true,
}) =>
    showActionBottomSheet(context, title: title, items: [
      if (showEdit) ActionSheetItem(label: editTitle, emit: 'edit', color: const Color(0xFF3FA9FF)),
      ActionSheetItem(label: deleteTitle, emit: 'delete', color: const Color(0xFFF1414C)),
    ]);
