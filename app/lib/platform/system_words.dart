import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

/// What each system calls its own things, for the app's sentences (internal 1335): the file
/// manager, where secrets are kept, what the device unlocks with. Each is the middle of a
/// sentence, so it carries its own article.
final class SystemWords {
  const SystemWords(this.platform, {this.tablet = false});

  /// This device's.
  static SystemWords get here => SystemWords(defaultTargetPlatform, tablet: _isTablet);

  final TargetPlatform platform;

  /// An iPad or an Android tablet, not a phone.
  final bool tablet;

  /// Whether the device's own screen (not the app's window, which Split View makes narrow) is a
  /// tablet's: the smallest iPad is 744 points across, an unfolded iPhone Duo 669.
  static bool get _isTablet {
    final screen = PlatformDispatcher.instance.displays.firstOrNull;
    return screen != null && screen.size.shortestSide / screen.devicePixelRatio >= 700;
  }

  /// What the device is called, in "on this …": "iPad", "Mac", "computer".
  String get deviceName => switch (platform) {
    TargetPlatform.iOS => tablet ? 'iPad' : 'iPhone',
    TargetPlatform.macOS => 'Mac',
    TargetPlatform.android => tablet ? 'tablet' : 'phone',
    _ => 'computer',
  };

  bool get isDesktop => switch (platform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  /// Whether the app is still being tried out here, which its version says.
  bool get experimental => platform == TargetPlatform.windows || platform == TargetPlatform.linux;

  bool get _apple => platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

  /// "…get it back from the Files app."
  String get fileManager => switch (platform) {
    TargetPlatform.macOS => 'the Finder',
    TargetPlatform.windows => 'File Explorer',
    TargetPlatform.linux => 'your file manager',
    _ => 'the Files app',
  };

  /// The device in "on this …".
  String get device => isDesktop ? 'computer' : 'device';

  /// Where tokens and passwords are kept: "…stays in this device’s Keychain."
  String get keyStore => switch (platform) {
    TargetPlatform.windows => 'this computer’s protected storage',
    TargetPlatform.linux => 'this computer’s keyring',
    TargetPlatform.android => 'this device’s secure storage',
    _ => 'this device’s Keychain',
  };

  /// Where a vault's key is kept: synced on Apple's systems.
  String get vaultKeyStore => _apple ? 'iCloud Keychain' : keyStore;

  /// [keyStore] refused: a Linux desktop may have no keyring, or a locked one.
  String get keyStoreFailed => platform == TargetPlatform.linux
      ? 'This computer’s keyring didn’t answer. Unlock it (or install one: GNOME Keyring or KWallet), then '
            'try again.'
      : '${keyStore[0].toUpperCase()}${keyStore.substring(1)} didn’t answer. Try again.';

  /// Whether other devices of the user's get a vault's key on their own.
  bool get syncsKeys => _apple;

  /// Whether the system shows a notification with the app closed (`TimedNotifications` can't).
  bool get notifiesWhenClosed => platform != TargetPlatform.linux;

  /// Why no vault can be locked here.
  String get cannotLock => switch (platform) {
    TargetPlatform.macOS => 'Set a password for this Mac in System Settings to lock vaults.',
    TargetPlatform.windows =>
      'Set up a PIN or Windows Hello in Settings › Accounts › Sign-in options to lock vaults.',
    TargetPlatform.linux =>
      'Linux doesn’t let apps check who’s at the computer, so vaults can’t be locked here. '
          'Lock your session instead.',
    _ => 'Set a passcode for this device in the Settings app to lock vaults.',
  };

  /// What unlocks it besides a face or a finger.
  String get passcode => switch (platform) {
    TargetPlatform.macOS => 'password',
    TargetPlatform.windows => 'PIN',
    _ => 'passcode',
  };
}
