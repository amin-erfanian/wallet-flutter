// Port of views/tools/passcode/set-passcode.vue: sheet route 'set-passcode'
// (full, empty title). Two slides (choose / confirm) that slide 0.4s ease;
// pops with the chosen passcode, or null when cancelled.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/single_instance/numpad_keyboard.dart';
import '../../../router/transitions.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

BottomSheetPage<String> setPasscodeSheetPage(GoRouterState state) => BottomSheetPage<String>(
      key: state.pageKey,
      name: state.name,
      size: const SheetSize.full(),
      title: ' ',
      child: const SetPasscode(),
    );

class SetPasscode extends StatefulWidget {
  const SetPasscode({super.key});

  @override
  State<SetPasscode> createState() => _SetPasscodeState();
}

class _SetPasscodeState extends State<SetPasscode> {
  String passcode = '';
  String confirmPasscode = '';
  int step = 1;
  bool errorMessage = false;

  String get headerText => errorMessage ? 'رمزها یکسان نیستن!\nدوباره انتخاب کن.' : 'انتخاب رمز عبور';

  void addDigit(int digit) {
    if (step == 1) {
      if (passcode.length >= 4) return;
      setState(() {
        passcode += '$digit';
        errorMessage = false;
      });
      if (passcode.length == 4) {
        Future.delayed(const Duration(milliseconds: 300), () {
          // Digit may have been deleted or sheet closed during the delay
          if (!mounted || passcode.length != 4) return;
          setState(() => step = 2);
        });
      }
    } else {
      if (confirmPasscode.length >= 4) return;
      setState(() => confirmPasscode += '$digit');
      if (confirmPasscode.length == 4) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (!mounted || confirmPasscode.length != 4) return;
          if (passcode == confirmPasscode) {
            Navigator.of(context).pop(passcode);
          } else {
            setState(() {
              errorMessage = true;
              step = 1;
              confirmPasscode = '';
              passcode = '';
            });
          }
        });
      }
    }
  }

  void deleteDigit() => setState(() {
        if (step == 1 && passcode.isNotEmpty) passcode = passcode.substring(0, passcode.length - 1);
        if (step == 2 && confirmPasscode.isNotEmpty) {
          confirmPasscode = confirmPasscode.substring(0, confirmPasscode.length - 1);
        }
      });

  Widget _slide(BuildContext context, String header, String value) {
    final p = context.palette;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: Text(header,
              textAlign: TextAlign.center,
              style: PoolatoTypography.labelMedium.copyWith(fontWeight: FontWeight.w600, height: 28 / 18, color: p.textOnMain10)),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 4; i++) ...[
                if (i > 1) SizedBox(width: space(4)),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: value.length >= i ? 1 : 0.4,
                  child: Container(width: 24, height: 24, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, constraints) => Directionality(
                textDirection: TextDirection.ltr,
                child: Stack(
                  children: [
                    // RTL 200%-wide strip: [confirm | choose], choose visible first;
                    // step 2 = translateX(100%) brings confirm in from the left.
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 400),
                      curve: kCssEase,
                      top: 0,
                      bottom: 0,
                      left: step == 1 ? -constraints.maxWidth : 0,
                      width: constraints.maxWidth * 2,
                      child: Row(
                        children: [
                          SizedBox(width: constraints.maxWidth, child: _slide(context, 'تایید رمز عبور', confirmPasscode)),
                          SizedBox(width: constraints.maxWidth, child: _slide(context, headerText, passcode)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        NumpadKeyboard(onDigit: addDigit, onDelete: deleteDigit),
      ],
    );
  }
}
