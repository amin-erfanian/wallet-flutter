// Port of components/common/base/base-toggle.vue (36x20 switch, 0.4s).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';

class BaseToggle extends StatelessWidget {
  const BaseToggle({super.key, required this.checked, this.onChanged, this.disabled = false});

  final bool checked;
  final ValueChanged<bool>? onChanged;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const duration = Duration(milliseconds: 400);
    return GestureDetector(
      onTap: disabled || onChanged == null ? null : () => onChanged!(!checked),
      child: AnimatedContainer(
        duration: duration,
        width: 36,
        height: 20,
        decoration: BoxDecoration(
          color: checked ? p.primary : p['toggle-track'],
          borderRadius: BorderRadius.circular(34),
        ),
        // The knob sits on the physical left and moves right when checked (CSS).
        child: AnimatedAlign(
          duration: duration,
          alignment: checked ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.all(3),
            width: 14,
            height: 14,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}
