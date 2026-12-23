// The 48px input of the 1.25 account pages (.edit-profile__input and
// .change-password__input, the same look): border-10, primary while focused,
// error when [isError]; a label above it (12px, on-surface-variant).
import 'package:flutter/material.dart';

import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class AccountFieldLabel extends StatelessWidget {
  const AccountFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: space(1)),
        child: Text(
          text,
          style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, color: context.palette.onSurfaceVariant),
        ),
      );
}

/// A label over its field, 1.5 apart (.edit-profile__field).
class AccountField extends StatelessWidget {
  const AccountField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [AccountFieldLabel(label), SizedBox(height: space(1.5)), child],
      );
}

TextStyle accountInputTextStyle(PoolatoColors p) =>
    TextStyle(fontFamily: kFontFamily, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: p.onSurface);

/// The box. With a [controller] it holds a text field; otherwise [child]
/// (a locked value or a picker button).
class AccountInput extends StatefulWidget {
  const AccountInput({
    super.key,
    this.controller,
    this.onChanged,
    this.child,
    this.prepend,
    this.append,
    this.locked = false,
    this.isError = false,
    this.obscureText = false,
    this.textDirection,
    this.autofillHints,
    this.padding,
    this.fieldKey,
  });

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final Widget? child;
  final Widget? prepend;
  final Widget? append;

  /// --locked: surface-container-high, on-surface-variant.
  final bool locked;
  final bool isError;
  final bool obscureText;
  final TextDirection? textDirection;
  final Iterable<String>? autofillHints;
  final EdgeInsetsGeometry? padding;
  final Key? fieldKey;

  @override
  State<AccountInput> createState() => _AccountInputState();
}

class _AccountInputState extends State<AccountInput> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final borderColor = widget.isError ? p.error : (_focus.hasFocus ? p.primary : p.border10);
    final style = accountInputTextStyle(p).copyWith(color: widget.locked ? p.onSurfaceVariant : null);
    final content = widget.controller != null
        ? TextField(
            key: widget.fieldKey,
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            obscureText: widget.obscureText,
            textDirection: widget.textDirection,
            // direction: ltr; text-align: right
            textAlign: TextAlign.right,
            autofillHints: widget.autofillHints,
            style: style,
            cursorColor: p.primary,
            decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
          )
        : DefaultTextStyle.merge(style: style, child: widget.child ?? const SizedBox());
    return Container(
      height: 48,
      padding: widget.padding ?? EdgeInsets.symmetric(horizontal: space(3.5)),
      decoration: BoxDecoration(
        color: widget.locked ? p.surfaceContainerHigh : p.surfaceContainer,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(space(3)),
      ),
      child: Row(
        children: [
          if (widget.prepend != null) ...[widget.prepend!, SizedBox(width: space(2.5))],
          Expanded(child: content),
          if (widget.append != null) ...[SizedBox(width: space(2.5)), widget.append!],
        ],
      ),
    );
  }
}
