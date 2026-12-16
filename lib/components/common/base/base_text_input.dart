// Ports of base-text-input.vue and base-password-input.vue.
// variant outlined (1px border, radius 8, padding 8/16) or text (no border).
// The hint sits on the bottom border (right: 16px) in the border color; errors turn it red.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import 'base_icon.dart';

enum InputVariant { outlined, text }

class BaseTextInput extends StatelessWidget {
  const BaseTextInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.variant = InputVariant.text,
    this.hint = '',
    this.hintBackground,
    this.isError = false,
    this.supportsPersianDigits = false,
    this.isNumber = false,
    this.prependIcon,
    this.appendIcon,
    this.prepend,
    this.append,
    this.obscureText = false,
    this.keyboardType,
    this.textDirection = TextDirection.rtl,
    this.autofillHints,
    this.enabled = true,
    this.maxLength,
    this.textInputAction,
    this.onSubmitted,
    this.textStyle,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final InputVariant variant;
  final String hint;
  final Color? hintBackground;
  final bool isError;
  final bool supportsPersianDigits;
  final bool isNumber;
  final String? prependIcon;
  final String? appendIcon;
  final Widget? prepend;
  final Widget? append;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextDirection textDirection;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final int? maxLength;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// Merged over the input text style (scoped ::v-deep overrides).
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final borderColor = isError ? p.error : p.border10;

    final input = _ControlledField(
      value: value,
      onChanged: onChanged,
      formatters: [
        if (supportsPersianDigits) const _PersianDigitsFormatter(),
        if (isNumber) FilteringTextInputFormatter.digitsOnly,
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      style: PoolatoTypography.bodyMedium
          .copyWith(color: enabled ? p.textOnMain10 : p.textOnMain30)
          .merge(textStyle),
      placeholder: placeholder,
      placeholderColor: p['input-placeholder'],
      obscureText: obscureText,
      keyboardType: keyboardType,
      textDirection: textDirection,
      autofillHints: autofillHints,
      enabled: enabled,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
    );

    final row = Row(
      children: [
        if (prepend != null) prepend! else if (prependIcon != null) BaseIcon(prependIcon!, size: 20, color: p.textOnMain10),
        if (prepend != null || prependIcon != null) SizedBox(width: space(2.5)),
        Expanded(child: input),
        if (append != null || appendIcon != null) SizedBox(width: space(2.5)),
        if (append != null) append! else if (appendIcon != null) BaseIcon(appendIcon!, size: 20, color: p.textOnMain10),
      ],
    );

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: variant == InputVariant.outlined
                ? EdgeInsets.symmetric(vertical: space(2), horizontal: space(4))
                : EdgeInsets.zero,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.r2x),
              border: variant == InputVariant.outlined ? Border.all(color: borderColor) : null,
            ),
            child: row,
          ),
          if (hint.isNotEmpty)
            Positioned(
              right: 16,
              bottom: -8,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: space(2)),
                color: hintBackground ?? p.containerBackground,
                child: Text(hint, style: PoolatoTypography.bodySmall.copyWith(color: borderColor)),
              ),
            ),
        ],
      ),
    );
  }
}

class BasePasswordInput extends StatefulWidget {
  const BasePasswordInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.variant = InputVariant.text,
    this.hint = '',
    this.isError = false,
    this.autofillHints,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final InputVariant variant;
  final String hint;
  final bool isError;
  final Iterable<String>? autofillHints;

  @override
  State<BasePasswordInput> createState() => _BasePasswordInputState();
}

class _BasePasswordInputState extends State<BasePasswordInput> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return BaseTextInput(
      value: widget.value,
      onChanged: widget.onChanged,
      placeholder: widget.placeholder,
      variant: widget.variant,
      hint: widget.hint,
      isError: widget.isError,
      obscureText: _hidden,
      autofillHints: widget.autofillHints,
      append: GestureDetector(
        onTap: () => setState(() => _hidden = !_hidden),
        child: BaseIcon(_hidden ? 'eye-slash' : 'eye', size: 20, color: context.palette.textOnMain10),
      ),
    );
  }
}

/// A TextField driven by `value` like v-model: keeps its own controller in sync.
class _ControlledField extends StatefulWidget {
  const _ControlledField({
    required this.value,
    required this.onChanged,
    required this.formatters,
    required this.style,
    required this.placeholderColor,
    this.placeholder,
    this.obscureText = false,
    this.keyboardType,
    this.textDirection = TextDirection.rtl,
    this.autofillHints,
    this.enabled = true,
    this.textInputAction,
    this.onSubmitted,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final List<TextInputFormatter> formatters;
  final TextStyle style;
  final Color placeholderColor;
  final String? placeholder;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextDirection textDirection;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_ControlledField> createState() => _ControlledFieldState();
}

class _ControlledFieldState extends State<_ControlledField> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(_ControlledField old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      onChanged: widget.onChanged,
      inputFormatters: widget.formatters,
      style: widget.style,
      obscureText: widget.obscureText,
      keyboardType: widget.keyboardType,
      textDirection: widget.textDirection,
      autofillHints: widget.autofillHints,
      enabled: widget.enabled,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      cursorColor: context.palette.primary,
      decoration: InputDecoration(
        isDense: true,
        border: InputBorder.none,
        contentPadding: EdgeInsets.symmetric(vertical: space(1.5)),
        hintText: widget.placeholder,
        hintStyle: widget.style.copyWith(color: widget.placeholderColor),
      ),
    );
  }
}

class _PersianDigitsFormatter extends TextInputFormatter {
  const _PersianDigitsFormatter();
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: persianToEnglishDigits(newValue.text));
}
