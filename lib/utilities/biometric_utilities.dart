// Port of utilities/biometric.utilities.js (@capgo/capacitor-native-biometric
// → local_auth). Biometric unlock is only offered on the Android app.
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

final LocalAuthentication _auth = LocalAuthentication();

/// Test seam: replace the platform calls.
@visibleForTesting
Future<bool> Function()? debugIsBiometricAvailable;
@visibleForTesting
Future<bool> Function()? debugVerifyBiometric;

/// True while the system biometric prompt is open. On some devices it sends
/// the app to `paused`; app.dart must not re-lock the app for that.
bool biometricPromptActive = false;

/// NativeBiometric.isAvailable(): biometric hardware with an enrolled
/// fingerprint/face.
Future<bool> isBiometricAvailable() async {
  if (debugIsBiometricAvailable != null) return debugIsBiometricAvailable!();
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    if (!await _auth.canCheckBiometrics) return false;
    return (await _auth.getAvailableBiometrics()).isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// Resolves to true on success; any failure or cancel resolves to false.
/// Prompt: title "پولاتو", "برای ادامه هویتت رو تایید کن", and the
/// [negativeButtonText] button.
Future<bool> verifyBiometric({String negativeButtonText = 'انصراف'}) async {
  if (debugVerifyBiometric != null) return debugVerifyBiometric!();
  biometricPromptActive = true;
  try {
    return await _auth.authenticate(
      // shown as the prompt's description (the Capacitor plugin's subtitle)
      localizedReason: 'برای ادامه هویتت رو تایید کن',
      biometricOnly: true,
      authMessages: [
        AndroidAuthMessages(
          signInTitle: 'پولاتو',
          signInHint: '',
          cancelButton: negativeButtonText,
        ),
      ],
    );
  } catch (_) {
    return false;
  } finally {
    biometricPromptActive = false;
  }
}
