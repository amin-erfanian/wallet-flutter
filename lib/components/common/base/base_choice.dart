// Ports of base-checkbox.vue and base-radio.vue.
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

/// base-checkbox: v-model is a list of selected values.
class BaseCheckbox<T> extends StatelessWidget {
  const BaseCheckbox({super.key, required this.value, required this.selected, required this.onChanged, required this.child});
  final T value;
  final List<T> selected;
  final ValueChanged<List<T>> onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isChecked = selected.contains(value);
    void toggle() => onChanged(isChecked ? (List.of(selected)..remove(value)) : [...selected, value]);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: toggle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 22.4,
            height: 22.4,
            child: Checkbox(
              value: isChecked,
              onChanged: (_) => toggle(),
              activeColor: p.secondary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          SizedBox(width: space(2)),
          DefaultTextStyle.merge(style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20), child: child),
        ],
      ),
    );
  }
}

/// base-radio: checked when modelValue == value.
class BaseRadio<T> extends StatelessWidget {
  const BaseRadio({super.key, required this.value, required this.groupValue, required this.onChanged, this.label = '', this.child});
  final T value;
  final T? groupValue;
  final ValueChanged<T> onChanged;
  final String label;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final checked = groupValue == value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              margin: const EdgeInsetsDirectional.only(end: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: checked ? p.primary : const Color(0xFFCCCCCC), width: 2),
              ),
              alignment: Alignment.center,
              child: checked
                  ? Container(width: 8, height: 8, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle))
                  : null,
            ),
            DefaultTextStyle.merge(
              style: TextStyle(
                fontFamily: kFontFamily,
                fontSize: 14,
                color: checked ? p.primary : const Color(0xFF333333),
                fontWeight: checked ? FontWeight.w700 : FontWeight.w400,
              ),
              child: child ?? Text(label),
            ),
          ],
        ),
      ),
    );
  }
}
