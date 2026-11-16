// Port of views/tools/passcode/verify-passcode.vue: sheet route
// `verify-passcode` (full, title ' '). The route pops with `true` once the
// current passcode (or biometric) is verified. A new route each time, so the
// entry starts empty and the biometric prompt opens again (the Vue v-if).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/passcode_entry.dart';
import '../../../router/transitions.dart';

BottomSheetPage<bool> verifyPasscodeSheetPage(GoRouterState state) =>
    BottomSheetPage<bool>(
      key: state.pageKey,
      name: state.name,
      size: const SheetSize.full(),
      title: ' ',
      child: const VerifyPasscode(),
    );

class VerifyPasscode extends StatelessWidget {
  const VerifyPasscode({super.key});

  @override
  Widget build(BuildContext context) => PasscodeEntry(
        title: 'رمز فعلی رو وارد کن',
        autoBiometric: true,
        onVerified: () => Navigator.of(context).pop(true),
      );
}
