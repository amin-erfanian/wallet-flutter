// Port of components/single-instance/numpad-keyboard.vue (LTR 3x4 grid).
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class NumpadKeyboard extends StatelessWidget {
  const NumpadKeyboard({super.key, required this.onDigit, required this.onDelete});
  final ValueChanged<int> onDigit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget key({int? digit, bool isDelete = false}) {
      if (digit == null && !isDelete) return const SizedBox();
      return _NumpadKey(
        onTap: isDelete ? onDelete : () => onDigit(digit!),
        child: isDelete
            // Same Material "backspace" glyph the SVG drew
            ? Icon(Icons.backspace_outlined, size: 24, color: p.textOnMain10)
            : Text('$digit', style: PoolatoTypography.titleMedium.copyWith(fontWeight: FontWeight.w500, color: p.textOnMain10)),
      );
    }

    final keys = [
      for (final n in [1, 2, 3, 4, 5, 6, 7, 8, 9]) key(digit: n),
      key(),
      key(digit: 0),
      key(isDelete: true),
    ];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(space(4), space(4), space(4), space(10) + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.vertical(top: Radius.circular(space(4))),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: space(2),
              crossAxisSpacing: space(2),
              childAspectRatio: 2.5,
              children: keys,
            ),
          ),
        ),
      ),
    );
  }
}

class _NumpadKey extends StatefulWidget {
  const _NumpadKey({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_NumpadKey> createState() => _NumpadKeyState();
}

class _NumpadKeyState extends State<_NumpadKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 200),
        scale: _pressed ? 0.95 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _pressed ? p.primary : p.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
