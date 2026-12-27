// The fields note-form-sheet.vue, check-form-sheet.vue and check-filters.vue
// draw the same way (their scoped CSS repeats): a label over a 48px outlined
// box, the date with its day steps, a select, a textarea, and the round
// delete and close buttons.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/jalaali_calculations.dart';
import '../common/base/base_icon.dart';
import '../general/loading_circle_tick.dart';

/// A 'jy/jm/jd' date moved by [days].
String shiftJalaaliDate(String date, int days) {
  final p = date.split('/').map((s) => int.tryParse(s) ?? 0).toList();
  final next = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
  return '${next.jy}/${next.jm}/${next.jd}';
}

/// What the keyboard covers of a sheet, past the inset the sheet itself pads
/// (the web page shrinks with the keyboard; a sheet's route doesn't).
double sheetKeyboardInset(BuildContext context) => math.max(
    0, MediaQuery.viewInsetsOf(context).bottom - MediaQuery.viewPaddingOf(context).bottom);

BoxDecoration formBoxDecoration(PoolatoColors p) => BoxDecoration(
      borderRadius: BorderRadius.circular(Radii.r3x),
      border: Border.all(color: p['surface-outline-variant']),
    );

/// arrow-left turned into a down chevron
class FormChevron extends StatelessWidget {
  const FormChevron({super.key});

  @override
  Widget build(BuildContext context) =>
      RotatedBox(quarterTurns: 3, child: BaseIcon('arrow-left', size: 18, color: context.palette['input-icon']));
}

/// A label (with an optional required star) over its field.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child, this.required = false});

  final String label;
  final Widget child;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: label),
            if (required) TextSpan(text: ' *', style: TextStyle(color: p.error)),
          ]),
          style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
        ),
        SizedBox(height: space(1.5)),
        child,
      ],
    );
  }
}

/// A box that opens a selection sheet: its value, or a muted placeholder.
class FormSelectBox extends StatelessWidget {
  const FormSelectBox({
    super.key,
    required this.text,
    required this.onTap,
    this.isEmpty = false,
    this.leading,
    this.horizontalPadding = 3,
  });

  final String text;
  final VoidCallback onTap;

  /// shown in the placeholder's colour
  final bool isEmpty;
  final Widget? leading;

  /// in space() units
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(horizontalPadding)),
          decoration: formBoxDecoration(p),
          child: Row(
            children: [
              if (leading != null) ...[leading!, SizedBox(width: space(2))],
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyMedium
                      .copyWith(color: isEmpty ? p['input-placeholder'] : p['input-text']),
                ),
              ),
              SizedBox(width: space(2)),
              const FormChevron(),
            ],
          ),
        ),
      ),
    );
  }
}

/// The date (opens the picker) with a day back / forward.
class FormDateBox extends StatelessWidget {
  const FormDateBox({super.key, required this.name, required this.date, required this.onOpen, required this.onChanged});

  /// prefixes the keys: `<name>-date`, `<name>-date-prev`, `<name>-date-next`
  final String name;
  final String date;
  final VoidCallback onOpen;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget step(String key, String label, int days, Widget icon) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: ValueKey('$name-date-$key'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(shiftJalaaliDate(date, days)),
            child: SizedBox(width: 32, height: 32, child: Center(child: icon)),
          ),
        );
    final chevron = BaseIcon('chevron-left', size: 16, color: p.onSurface);
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
      decoration: formBoxDecoration(p),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              key: ValueKey('$name-date'),
              behavior: HitTestBehavior.opaque,
              onTap: onOpen,
              child: Row(
                children: [
                  BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                  SizedBox(width: space(2)),
                  Flexible(
                    child: Text(formatJalaaliFullDate(date),
                        style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text'])),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: space(1)),
          // RTL: right goes back a day, left goes forward
          step('prev', 'روز قبل', -1, Transform.flip(flipX: true, child: chevron)),
          SizedBox(width: space(1)),
          step('next', 'روز بعد', 1, chevron),
        ],
      ),
    );
  }
}

class FormTextArea extends StatelessWidget {
  const FormTextArea({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.rows,
    required this.minHeight,
    this.onChanged,
  });

  final TextEditingController controller;
  final String placeholder;
  final int rows;
  final double minHeight;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    OutlineInputBorder border(Color color) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.r3x), borderSide: BorderSide(color: color));
    return TextField(
      controller: controller,
      onChanged: onChanged,
      minLines: rows,
      maxLines: rows,
      keyboardType: TextInputType.multiline,
      style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text']),
      decoration: InputDecoration(
        isDense: true,
        constraints: BoxConstraints(minHeight: minHeight),
        hintText: placeholder,
        hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
        contentPadding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
        enabledBorder: border(p['surface-outline-variant']),
        focusedBorder: border(p.primary),
      ),
    );
  }
}

/// The 48px round delete button beside a form's submit.
class FormDeleteButton extends StatelessWidget {
  const FormDeleteButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    required this.isDeleting,
    required this.isComplete,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isDeleting;
  final bool isComplete;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: isDeleting ? null : onTap,
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: isDeleting
                ? LoadingCircleTick(isLoadingComplete: isComplete)
                : const BaseIcon('trash-bin', size: 24, color: Colors.white),
          ),
        ),
      );
}

/// A sheet header's 36px round button (copy, close).
class SheetRoundButton extends StatelessWidget {
  const SheetRoundButton({super.key, required this.icon, required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainerLowest),
          child: BaseIcon(icon, size: 18, color: p.onSurface),
        ),
      ),
    );
  }
}

/// The pages' last card: a plus on a tile and a line (.add-card).
class AddCard extends StatelessWidget {
  const AddCard({super.key, required this.text, required this.onTap, this.color});

  final String text;

  /// the plus and the text; on-surface when not given
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: 14),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r4x)),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                child: BaseIcon('add', size: 18, color: color ?? p.onSurface),
              ),
              SizedBox(width: space(3)),
              Expanded(child: Text(text, style: PoolatoTypography.bodyMedium.copyWith(color: color ?? p.onSurface))),
            ],
          ),
        ),
      ),
    );
  }
}
