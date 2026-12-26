// The vault lock's rules: off by default, the delay in the background, settings per vault
// that stick, a new launch locked, changes confirmed first.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/device_auth.dart';
import 'package:note_duo/services/services.dart';

import '../bootstrap/support.dart' show FakeDeviceAuth;

void main() {
  late MemoryPreferencesStore prefs;
  late DateTime now;

  setUp(() {
    prefs = MemoryPreferencesStore();
    now = DateTime(2026, 11, 24, 9);
  });

  Future<ProviderContainer> launch(String id, FakeDeviceAuth auth) async {
    final container = ProviderContainer(
      overrides: [
        openVaultIdProvider.overrideWithValue(id),
        deviceAuthProvider.overrideWithValue(auth),
        lockClockProvider.overrideWithValue(() => now),
        preferencesStoreProvider.overrideWith((ref) async => prefs),
      ],
    );
    addTearDown(container.dispose);
    container.listen(vaultLockProvider, (_, _) {});
    expect(
      container.read(vaultLockProvider).isCovered,
      isTrue,
      reason: 'covered until the settings are read',
    );
    await container.read(devicePreferencesProvider.future);
    return container;
  }

  test('locks after the chosen time in the background; settings stick per vault', () async {
    final auth = FakeDeviceAuth();
    final c = await launch('v', auth);
    VaultLockState state() => c.read(vaultLockProvider);
    final lock = c.read(vaultLockProvider.notifier);
    expect(state().isCovered, isFalse, reason: 'off by default');
    lock
      ..didEnterBackground()
      ..didBecomeActive();
    expect(state().isLocked, isFalse);

    expect(await lock.setEnabled(true), isTrue);
    expect(auth.reasons, ['Turn on the vault lock'], reason: 'turning it on asks first');
    expect(state().isLocked, isFalse, reason: 'just confirmed: not locked');
    await lock.setRequireAfter(60);
    lock.didEnterBackground();
    expect((state().isObscured, state().isLocked), (true, false));
    now = now.add(const Duration(seconds: 30));
    lock.didBecomeActive();
    expect((state().isObscured, state().isLocked), (false, false));
    lock.didEnterBackground();
    now = now.add(const Duration(seconds: 61));
    lock.didBecomeActive();
    expect(state().isLocked, isTrue);
    expect(await lock.unlock(), isTrue);
    expect(state().isCovered, isFalse);

    await lock.setRequireAfter(0);
    lock.didEnterBackground();
    expect(state().isLocked, isTrue, reason: 'Immediately: locked as it leaves');
    await c.read(devicePreferencesProvider.notifier).flush();

    // A new launch starts locked; a failed Face ID keeps it so; another vault isn't.
    final relaunched = await launch('v', FakeDeviceAuth(succeeds: false));
    expect(relaunched.read(vaultLockProvider).isLocked, isTrue);
    expect(relaunched.read(vaultLockProvider).settings, const VaultLockSettings(isEnabled: true));
    expect(await relaunched.read(vaultLockProvider.notifier).unlock(), isFalse);
    expect(relaunched.read(vaultLockProvider).isLocked, isTrue);
    expect((await launch('other', FakeDeviceAuth())).read(vaultLockProvider).isLocked, isFalse);
  });

  test('inactive only (Control Center, the prompt itself) covers but never locks', () async {
    final c = await launch('v', FakeDeviceAuth());
    final lock = c.read(vaultLockProvider.notifier);
    await lock.setEnabled(true);
    lock.didBecomeInactive();
    expect((c.read(vaultLockProvider).isObscured, c.read(vaultLockProvider).isLocked), (true, false));
    now = now.add(const Duration(hours: 2));
    lock.didBecomeActive();
    expect(c.read(vaultLockProvider).isCovered, isFalse);
  });

  test('a clock turned back locks; the delay and the key are confirmed while the lock is on', () async {
    final auth = FakeDeviceAuth();
    final c = await launch('v', auth);
    final lock = c.read(vaultLockProvider.notifier);
    expect(await lock.confirm('Show the key'), isTrue);
    expect(auth.reasons, isEmpty, reason: 'no lock: not asked');

    await lock.setEnabled(true);
    expect(await lock.setRequireAfter(3600), isTrue);
    expect(auth.reasons.last, 'Change the vault lock');
    lock.didEnterBackground();
    now = now.subtract(const Duration(minutes: 5));
    lock.didBecomeActive();
    expect(c.read(vaultLockProvider).isLocked, isTrue);

    auth.succeeds = false;
    expect(await lock.setRequireAfter(0), isFalse);
    expect(c.read(vaultLockProvider).settings.requireAfter, 3600);
    expect(await lock.confirm('Show the key'), isFalse);
  });

  test('a change Face ID refuses, or with no passcode, is not made; asks once by itself', () async {
    final auth = FakeDeviceAuth(succeeds: false);
    final c = await launch('v', auth);
    final lock = c.read(vaultLockProvider.notifier);
    expect(await lock.setEnabled(true), isFalse);
    expect(c.read(vaultLockProvider).settings.isEnabled, isFalse);
    auth
      ..hasPasscode = false
      ..reasons.clear();
    expect(await lock.setEnabled(true), isFalse);
    expect(auth.reasons, isEmpty, reason: 'no passcode: nothing to ask');

    auth
      ..hasPasscode = true
      ..succeeds = true;
    await lock.setEnabled(true);
    lock.didEnterBackground();
    auth
      ..succeeds = false
      ..reasons.clear();
    await lock.unlockOnItsOwn();
    await lock.unlockOnItsOwn();
    expect(auth.reasons, ['Unlock your vault'], reason: 'after a cancel only the button asks');
    expect(await lock.unlock(), isFalse);
    expect(auth.reasons, hasLength(2));

    auth.succeeds = true;
    expect(await lock.setEnabled(false), isTrue, reason: 'turning it off asks too');
    expect(auth.reasons.last, 'Turn off the vault lock');
  });

  test('settings are kept per vault in the preferences, in an earlier version’s shape, and forgotten', () {
    var p = const DevicePreferences().withVaultLock(
      'a',
      const VaultLockSettings(isEnabled: true, requireAfter: 300),
    );
    p = p.withVaultLock('b', const VaultLockSettings(isEnabled: true));
    expect(p.json['vault.lock'], {
      'a': {'isEnabled': true, 'requireAfter': 300},
      'b': {'isEnabled': true, 'requireAfter': 0},
    });
    expect(p.vaultLock('a'), const VaultLockSettings(isEnabled: true, requireAfter: 300));
    p = p.withVaultLock('a', null);
    expect(p.vaultLock('a'), const VaultLockSettings());
    expect(identical(p.withVaultLock('zzz', null), p), isTrue, reason: 'nothing to forget: unchanged');
    expect(
      [for (final d in VaultLockSettings.delayChoices) lockDelayName(d)],
      ['Immediately', 'After 1 minute', 'After 5 minutes', 'After 15 minutes', 'After 1 hour'],
    );
  });
}
