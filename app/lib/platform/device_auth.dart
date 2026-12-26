import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart' show IOSAuthMessages;

/// What the device unlocks with; none: the passcode only. Windows asks in its own window for a
/// face, a finger or the PIN, and doesn't say which.
enum Biometry { faceID, touchID, opticID, windowsHello, none }

String biometryName(Biometry b) => switch (b) {
  Biometry.faceID => 'Face ID',
  Biometry.touchID => 'Touch ID',
  Biometry.opticID => 'Optic ID',
  Biometry.windowsHello => 'Windows Hello',
  Biometry.none => 'Passcode',
};

/// Asking the device's owner to confirm it's them: Face ID or Touch ID, the passcode as the
/// fallback.
abstract interface class DeviceAuth {
  Future<Biometry> biometry();

  /// Whether the device has a passcode: without one nothing can be locked.
  Future<bool> canAuthenticate();

  /// False when it was cancelled or failed.
  Future<bool> authenticate(String reason);
}

/// `local_auth` (the Flutter team's package: `LAContext` on iOS and macOS, Windows Hello, Android's
/// prompt; nothing on Linux, where [canAuthenticate] says no).
final class LocalDeviceAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<Biometry> biometry() async {
    if (defaultTargetPlatform == TargetPlatform.windows) return Biometry.windowsHello;
    try {
      final kinds = await _auth.getAvailableBiometrics();
      if (kinds.contains(BiometricType.face)) return Biometry.faceID;
      if (kinds.contains(BiometricType.fingerprint)) return Biometry.touchID;
      if (kinds.contains(BiometricType.iris)) return Biometry.opticID;
    } on Object {
      // No biometry: the passcode.
    }
    return Biometry.none;
  }

  @override
  Future<bool> canAuthenticate() async {
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        authMessages: const [IOSAuthMessages(localizedFallbackTitle: 'Use Passcode')],
      );
    } on Object {
      return false;
    }
  }
}

final deviceAuthProvider = Provider<DeviceAuth>((ref) => LocalDeviceAuth());

/// What this device unlocks with, asked once.
final biometryProvider = FutureProvider<Biometry>((ref) => ref.watch(deviceAuthProvider).biometry());

/// Whether this device has a passcode (nothing can be locked without one), asked once.
final canAuthenticateProvider = FutureProvider<bool>(
  (ref) => ref.watch(deviceAuthProvider).canAuthenticate(),
);
