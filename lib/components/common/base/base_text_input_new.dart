// Port of components/common/base/base-text-input-new.vue: an outlined field
// (radius 12, padding 12) with an optional label (+ required star), prepend /
// append icons, a clear button, a hint row (with an info icon) and a
// "length/max" counter. The outline turns primary while focused, error red
// with isError, and everything goes to the disabled colour when disabled.
//
// Like the Vue input, the field always shows exactly what the parent holds:
// a value the parent rejects or reformats (card spacing, commas) is put back.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import 'base_icon.dart';

class BaseTextInputNew extends StatefulWidget {
  const BaseTextInputNew({
    super.key,
    required this.value,
    required this.onChanged,
    this.name,
    this.label = '',
    this.placeholder = '',
    this.direction = TextDirection.rtl,
    this.prependIcon = '',
    this.prepend,
    this.appendIcon = '',
    this.append,
    this.clearable = false,
    this.hint = '',
    this.hintIcon = false,
    this.maxLength = 0,
    this.isError = false,
    this.required = false,
    this.disabled = false,
    this.supportsPersianDigits = false,
    this.isNumber = false,
    this.keyboardType,
    this.onFocus,
    this.focusNode,
    this.autofocus = false,
    this.textInputAction,
    this.onSubmitted,
    this.readOnly = false,
    this.onTap,
  });

  final String value;
  final ValueChanged<String> onChanged;

  /// The input's `name` (used as a key in tests).
  final String? name;
  final String label;
  final String placeholder;

  /// `dir`: numbers are typed left-to-right but sit at the start of the field
  /// like the rest of the RTL form.
  final TextDirection direction;
  final String prependIcon;
  final Widget? prepend;

  /// Shown at the end of the field, before the clear button; icons in a
  /// subfolder are named with it, e.g. 'banks/melli'.
  final String appendIcon;
  final Widget? append;
  final bool clearable;
  final String hint;
  final bool hintIcon;

  /// Shows "entered/max" under the input and caps the input length.
  final int maxLength;
  final bool isError;
  final bool required;
  final bool disabled;
  final bool supportsPersianDigits;
  final bool isNumber;

  /// `inputmode`.
  final TextInputType? keyboardType;

  /// `@focus`.
  final VoidCallback? onFocus;
  final FocusNode? focusNode;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// `readonly`: shows the value without taking input; the whole field is
  /// then a button calling [onTap] (the pickers that open a selection sheet).
  final bool readOnly;
  final VoidCallback? onTap;

  @override
  State<BaseTextInputNew> createState() => _BaseTextInputNewState();
}

class _BaseTextInputNewState extends State<BaseTextInputNew> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focus.hasFocus == _focused) return;
    setState(() => _focused = _focus.hasFocus);
    if (_focused) widget.onFocus?.call();
  }

  @override
  void didUpdateWidget(BaseTextInputNew old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_onFocusChange);
      _focus.addListener(_onFocusChange);
    }
    _syncText();
  }

  // keep the input showing exactly what the model holds
  void _syncText() {
    if (widget.value == _controller.text) return;
    _controller.value = TextEditingValue(
      text: widget.value,
      selection: TextSelection.collapsed(offset: widget.value.length),
    );
  }

  void _handleInput(String raw) {
    var value = raw;
    if (widget.supportsPersianDigits) value = persianToEnglishDigits(value);
    if (widget.isNumber) value = value.replaceAll(RegExp('[^0-9]'), '');
    widget.onChanged(value);
    // the parent may reformat or reject the value: after it rebuilt (or
    // didn't), put back what it holds
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncText();
    });
  }

  void _clear() {
    widget.onChanged('');
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _ownFocus?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final disabled = widget.disabled;
    final disabledColor = p.disabled;

    Color outline = p['surface-outline-variant'];
    Color labelColor = p.onSurfaceVariant;
    Color supportColor = p.onSurfaceVariant;
    if (_focused) {
      outline = p.primary;
      labelColor = p.primary;
    }
    if (widget.isError) {
      outline = p.error;
      labelColor = p.error;
      supportColor = p.error;
    }
    final iconColor = disabled ? disabledColor : p['input-icon'];
    final valueColor = disabled ? disabledColor : p['input-text'];
    if (disabled) {
      outline = disabledColor;
      labelColor = disabledColor;
      supportColor = disabledColor;
    }

    final isClearVisible = widget.clearable && !disabled && widget.value.isNotEmpty;
    final hasSupportRow = widget.hint.isNotEmpty || widget.maxLength > 0;
    final valueStyle = PoolatoTypography.bodyMedium.copyWith(color: valueColor);

    final Widget field = TextField(
      key: widget.name == null ? null : ValueKey('input-${widget.name}'),
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      enabled: !disabled,
      readOnly: widget.readOnly,
      canRequestFocus: !widget.readOnly,
      enableInteractiveSelection: !widget.readOnly,
      onChanged: _handleInput,
      onSubmitted: widget.onSubmitted,
      textInputAction: widget.textInputAction,
      keyboardType: widget.keyboardType,
      // autocomplete="off"
      autocorrect: false,
      enableSuggestions: false,
      textDirection: widget.direction,
      // [dir='ltr'] { text-align: right }: at the start of the RTL form
      textAlign: TextAlign.right,
      inputFormatters: [
        if (widget.maxLength > 0) LengthLimitingTextInputFormatter(widget.maxLength),
      ],
      style: valueStyle,
      cursorColor: p.primary,
      decoration: InputDecoration(
        isDense: true,
        isCollapsed: true,
        border: InputBorder.none,
        hintText: widget.placeholder,
        hintTextDirection: TextDirection.rtl,
        hintStyle: valueStyle.copyWith(color: disabled ? disabledColor : p['input-placeholder']),
      ),
    );

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label.isNotEmpty) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: widget.label),
                if (widget.required)
                  TextSpan(text: '*', style: TextStyle(color: disabled ? labelColor : p.error)),
              ]),
              style: PoolatoTypography.bodySmall.copyWith(color: labelColor),
            ),
          ),
          SizedBox(height: space(1.5)),
        ],
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.all(space(3)),
          decoration: BoxDecoration(
            border: Border.all(color: outline),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Row(
            children: [
              if (widget.prepend != null)
                widget.prepend!
              else if (widget.prependIcon.isNotEmpty)
                BaseIcon(widget.prependIcon, size: 20, color: iconColor),
              if (widget.prepend != null || widget.prependIcon.isNotEmpty) SizedBox(width: space(2)),
              Expanded(child: field),
              if (widget.appendIcon.isNotEmpty) ...[
                SizedBox(width: space(2)),
                BaseIcon(widget.appendIcon, size: 20, color: iconColor),
              ],
              if (isClearVisible) ...[
                SizedBox(width: space(2)),
                Semantics(
                  button: true,
                  label: 'پاک کردن',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _clear,
                    child: BaseIcon('close', size: 20, color: iconColor),
                  ),
                ),
              ],
              if (widget.append != null) ...[SizedBox(width: space(2)), widget.append!],
            ],
          ),
        ),
        if (hasSupportRow) ...[
          SizedBox(height: space(1.5)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(3)),
            child: DefaultTextStyle.merge(
              style: PoolatoTypography.bodySmall.copyWith(color: supportColor),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.hint.isNotEmpty)
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.hintIcon) ...[
                            BaseIcon('info-circle', size: 14, color: supportColor),
                            SizedBox(width: space(1)),
                          ],
                          Flexible(child: Text(widget.hint)),
                        ],
                      ),
                    ),
                  if (widget.maxLength > 0) ...[
                    const Spacer(),
                    Text(
                      '${widget.value.length}/${widget.maxLength}',
                      textDirection: TextDirection.ltr,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );

    if (!widget.readOnly) return column;
    return Semantics(
      button: true,
      label: widget.label.isEmpty ? null : widget.label,
      child: GestureDetector(
        key: widget.name == null ? null : ValueKey('field-${widget.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : widget.onTap,
        child: IgnorePointer(child: column),
      ),
    );
  }
}
