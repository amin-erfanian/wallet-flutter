// The هزینه / درآمد switch of category-list.vue and add-category.vue: two
// buttons over a half-width slider (expense on the right in RTL, income on
// the left), 0.3s ease. The pages differ only in colours and padding.
import 'package:flutter/material.dart';

import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';

class CategoryTypeSelector extends StatelessWidget {
  const CategoryTypeSelector({
    super.key,
    required this.type,
    required this.onChanged,
    required this.incomeColor,
    required this.backgroundColor,
    required this.buttonPadding,
    this.activeTextColor = const Color(0xFFFFFFFF),
    this.hasShadow = false,
  });

  final String type;
  final ValueChanged<String> onChanged;
  final Color incomeColor;
  final Color backgroundColor;
  final EdgeInsets buttonPadding;
  final Color activeTextColor;
  final bool hasShadow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const duration = Duration(milliseconds: 300);
    final isExpense = type == 'expense';

    Widget button(String value, String label) => Expanded(
          child: GestureDetector(
            key: ValueKey('type-$value'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: Padding(
              padding: buttonPadding,
              child: AnimatedDefaultTextStyle(
                duration: duration,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kFontFamily,
                  fontSize: 16,
                  color: type == value ? activeTextColor : p.textOnMain10,
                ),
                child: Text(label),
              ),
            ),
          ),
        );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(space(2)),
        boxShadow: hasShadow
            ? [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)]
            : null,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: duration,
              curve: Curves.ease,
              alignment: isExpense ? Alignment.centerRight : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: BoxDecoration(
                    color: isExpense ? p.error : incomeColor,
                    borderRadius: BorderRadius.circular(space(2)),
                  ),
                ),
              ),
            ),
          ),
          Row(children: [button('expense', 'هزینه'), button('income', 'درآمد')]),
        ],
      ),
    );
  }
}
