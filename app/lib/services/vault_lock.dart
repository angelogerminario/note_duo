// "Lock with Face ID": a per-vault option, off by default, for any vault,
// encrypted or not; kept in the device preferences, never in the vault. It locks when the vault
// opens (launch, switch) and after the app was in the background for `requireAfter` seconds (0: at
// once), never while the app is only inactive (Control Center, the Face ID prompt itself). The
// passcode works as a fallback.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/device_auth.dart';
import 'device_preferences.dart';
import 'open_vault.dart';

@immutable
final class VaultLockSettings {
  const VaultLockSettings({this.isEnabled = false, this.requireAfter = 0});

  final bool isEnabled;

  /// Seconds in the background before the vault locks again (0: at once).
  final int requireAfter;

  static const delayChoices = [0, 60, 300, 900, 3600];

  /// As `preferences.json` keeps it.
  Map<String, Object?> toJson() => {'isEnabled': isEnabled, 'requireAfter': requireAfter};

  static VaultLockSettings fromJson(Object? json) => switch (json) {
    {'isEnabled': final bool enabled, 'requireAfter': final int after} => VaultLockSettings(
      isEnabled: enabled,
      requireAfter: after,
    ),
    _ => const VaultLockSettings(),
  };

  VaultLockSettings copyWith({bool? isEnabled, int? requireAfter}) => VaultLockSettings(
    isEnabled: isEnabled ?? this.isEnabled,
    requireAfter: requireAfter ?? this.requireAfter,
  );

  @override
  bool operator ==(Object other) =>
      other is VaultLockSettings && other.isEnabled == isEnabled && other.requireAfter == requireAfter;

  @override
  int get hashCode => Object.hash(isEnabled, requireAfter);
}

String lockDelayName(int seconds) => switch (seconds) {
  0 => 'Immediately',
  60 => 'After 1 minute',
  3600 => 'After 1 hour',
  _ => 'After ${seconds ~/ 60} minutes',
};

/// Each vault's lock settings on this device: vault id → `VaultLockSettings.toJson`.
const _vaultLocks = Preference<Map<String, Object?>?>('vault.lock', Saved.map);

extension VaultLockPreferences on DevicePreferences {
  VaultLockSettings vaultLock(String id) => VaultLockSettings.fromJson(get(_vaultLocks)?[id]);

  /// [settings] for [id]; null forgets them.
  DevicePreferences withVaultLock(String id, VaultLockSettings? settings) {
    final all = {...?get(_vaultLocks)};
    if (settings == null) {
      if (!all.containsKey(id)) return this;
      all.remove(id);
    } else {
      all[id] = settings.toJson();
    }
    return withValue(_vaultLocks, all);
  }
}

@immutable
final class VaultLockState {
  const VaultLockState({
    this.settings = const VaultLockSettings(),
    this.isLocked = false,
    this.isObscured = false,
    this.isAuthenticating = false,
    this.isPending = false,
  });

  final VaultLockSettings settings;
  final bool isLocked;

  /// The app is inactive or in the background with the lock on: the content is covered.
  final bool isObscured;
  final bool isAuthenticating;

  /// The settings aren't read yet: covered, nothing to ask.
  final bool isPending;

  bool get isCovered => isLocked || isObscured || isPending;

  VaultLockState copyWith({
    VaultLockSettings? settings,
    bool? isLocked,
    bool? isObscured,
    bool? isAuthenticating,
  }) => VaultLockState(
    settings: settings ?? this.settings,
    isLocked: isLocked ?? this.isLocked,
    isObscured: isObscured ?? this.isObscured,
    isAuthenticating: isAuthenticating ?? this.isAuthenticating,
  );
}

/// The open vault's id (null: none open); tests set it.
final openVaultIdProvider = Provider<String?>(
  (ref) => ref.watch(openVaultProvider.select((v) => v.value?.record.id)),
);

/// The clock background time is measured with (tests set it).
final lockClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The open vault's lock. Rebuilt (locked again when the lock is on) when another vault opens.
final vaultLockProvider = NotifierProvider<VaultLock, VaultLockState>(VaultLock.new);

class VaultLock extends Notifier<VaultLockState> {
  DateTime? _backgroundedAt;

  /// Ask once by itself each time it locks; after a cancel, only the button asks.
  var _promptsOnItsOwn = true;
  String? _id;

  DeviceAuth get _auth => ref.read(deviceAuthProvider);

  @override
  VaultLockState build() {
    _id = ref.watch(openVaultIdProvider);
    // Rebuilt once when the preferences are read, not on each change of them.
    final loaded = ref.watch(devicePreferencesProvider.select((p) => p.hasValue));
    _backgroundedAt = null;
    _promptsOnItsOwn = true;
    final id = _id;
    if (id == null) return const VaultLockState();
    if (!loaded) return const VaultLockState(isPending: true);
    final settings = ref.read(devicePreferencesProvider).requireValue.vaultLock(id);
    return VaultLockState(settings: settings, isLocked: settings.isEnabled);
  }

  // Scene phases.

  void didEnterBackground() {
    _backgroundedAt = ref.read(lockClockProvider)();
    if (!state.settings.isEnabled) return;
    state = state.copyWith(isObscured: true);
    if (state.settings.requireAfter == 0) _lockNow();
  }

  void didBecomeInactive() {
    if (state.settings.isEnabled) state = state.copyWith(isObscured: true);
  }

  void didBecomeActive() {
    final since = _backgroundedAt;
    if (since != null && state.settings.isEnabled && !state.isLocked) {
      final away = ref.read(lockClockProvider)().difference(since);
      // Less than nothing: the clock was turned back meanwhile.
      if (away.isNegative || away >= Duration(seconds: state.settings.requireAfter)) _lockNow();
    }
    _backgroundedAt = null;
    state = state.copyWith(isObscured: false);
  }

  void _lockNow() {
    state = state.copyWith(isLocked: true);
    _promptsOnItsOwn = true;
  }

  // Unlocking.

  /// The lock screen showed with the app in front: asks once without a tap.
  Future<void> unlockOnItsOwn() async {
    if (!state.isLocked || !_promptsOnItsOwn) return;
    _promptsOnItsOwn = false;
    await unlock();
  }

  Future<bool> unlock() async {
    if (!state.isLocked || state.isAuthenticating) return !state.isLocked;
    final id = _id;
    state = state.copyWith(isAuthenticating: true);
    final ok = await _auth.authenticate('Unlock your vault');
    if (!ref.mounted || id != _id) return false;
    state = state.copyWith(isAuthenticating: false, isLocked: ok ? false : null);
    return ok;
  }

  // Settings.

  /// Turning it on asks for Face ID or the passcode first (so the user knows it works);
  /// turning it off too (so someone holding the unlocked phone can't just switch it off).
  /// False when it wasn't changed.
  Future<bool> setEnabled(bool enabled) async {
    if (enabled == state.settings.isEnabled) return true;
    if (!await _auth.canAuthenticate()) return false;
    final reason = enabled ? 'Turn on the vault lock' : 'Turn off the vault lock';
    if (!await _auth.authenticate(reason)) return false;
    if (!ref.mounted) return false;
    await _save(state.settings.copyWith(isEnabled: enabled));
    return true;
  }

  /// How long the app may be away; a longer time would keep a vault open, so it is confirmed too.
  Future<bool> setRequireAfter(int seconds) async {
    if (seconds == state.settings.requireAfter) return true;
    if (!await confirm('Change the vault lock')) return false;
    await _save(state.settings.copyWith(requireAfter: seconds));
    return true;
  }

  /// Asks for Face ID or the passcode when the lock is on, before the vault's key is shown or saved
  /// to a file. True without a lock.
  Future<bool> confirm(String reason) async {
    if (!state.settings.isEnabled) return true;
    return await _auth.authenticate(reason) && ref.mounted;
  }

  Future<void> _save(VaultLockSettings settings) async {
    final id = _id;
    if (id == null) return;
    state = state.copyWith(settings: settings);
    await ref.read(devicePreferencesProvider.notifier).change((p) => p.withVaultLock(id, settings));
  }
}
