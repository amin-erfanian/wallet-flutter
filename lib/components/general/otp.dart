// Port of components/general/otp.vue: N boxes (56px high, 24px digits, LTR),
// Persian digits converted, paste/SMS autofill fills all boxes, onComplete
// fires when every box is filled.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/persian_to_english_digits_utilities.dart';

class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.value, required this.onChanged, this.length = 5, this.onComplete});
  final String value;
  final ValueChanged<String> onChanged;
  final int length;
  final ValueChanged<String>? onComplete;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  /// v-model: the parent can reset the code (e.g. after "ارسال مجدد").
  @override
  void didUpdateWidget(OtpInput old) {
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
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String raw) {
    final digits = persianToEnglishDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
    final value = digits.length > widget.length ? digits.substring(0, widget.length) : digits;
    if (value != raw) {
      _controller.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    }
    widget.onChanged(value);
    setState(() {});
    if (value.length == widget.length) widget.onComplete?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = _controller.text;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GestureDetector(
        onTap: () => _focus.requestFocus(),
        child: Stack(
          children: [
            Row(
              children: [
                for (var i = 0; i < widget.length; i++) ...[
                  if (i > 0) SizedBox(width: space(2)),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _focus.hasFocus && i == text.length.clamp(0, widget.length - 1) ? p.secondary : p.border10,
                        ),
                      ),
                      child: Text(
                        i < text.length ? text[i] : '',
                        style: TextStyle(fontFamily: kFontFamily, fontSize: 24, color: p.textOnMain10),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [LengthLimitingTextInputFormatter(widget.length * 2)],
                  onChanged: _onChanged,
                  showCursor: false,
                  enableInteractiveSelection: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
