// The vault lock in the app: the cover at launch and after the background, Face ID asked
// once by itself then by the button, Settings.
import 'package:flutter/widgets.dart' show AppLifecycleState, Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';

import '../git_ui/sync_pages_test.dart' show openSettings, tapKey;
import 'support.dart';

Finder key(String k) => find.byKey(Key(k));

Future<void> lifecycle(WidgetTester tester, List<AppLifecycleState> states) async {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  const locked = {
    'vaultLock': {
      'a': {'isEnabled': true, 'requireAfter': 0},
    },
  };

  testWidgets('a locked vault opens covered, asks once by itself, then the button unlocks', (tester) async {
    final auth = FakeDeviceAuth(succeeds: false);
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      preferences: MemoryPreferencesStore({...locked}),
      auth: auth,
    );
    expect(key('vault-lock-cover'), findsOneWidget);
    expect(find.text('Alpha'), findsWidgets);
    expect(auth.reasons, ['Unlock your vault'], reason: 'asked once by itself');
    expect(find.text('Unlock with Face ID'), findsOneWidget);

    auth.succeeds = true;
    await tapKey(tester, 'app-lock-unlock');
    expect(key('vault-lock-cover'), findsNothing);

    // In the background with "Immediately": covered (the app switcher), locked, asked again.
    await lifecycle(tester, [AppLifecycleState.inactive]);
    expect(key('vault-lock-cover'), findsOneWidget, reason: 'inactive: covered');
    expect(key('app-lock-unlock'), findsNothing, reason: 'not locked');
    await lifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.paused]);
    await lifecycle(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    expect(auth.reasons, hasLength(3));
    expect(key('vault-lock-cover'), findsNothing, reason: 'Face ID said yes');
    await closeApp(tester);
  });

  testWidgets('Settings › Lock with Face ID: on after Face ID, the delay, a refusal', (tester) async {
    final auth = FakeDeviceAuth();
    final prefs = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      preferences: prefs,
      auth: auth,
    );
    expect(key('vault-lock-cover'), findsNothing, reason: 'off by default');
    await openSettings(tester);
    expect(find.text('Vault Lock'), findsOneWidget);
    await tapKey(tester, 'settings-vault-lock');
    expect(find.textContaining('Works for any vault, encrypted or not.'), findsOneWidget);
    await tapKey(tester, 'vault-lock-switch');
    expect(auth.reasons, ['Turn on the vault lock']);
    expect(find.textContaining('also hidden in the app switcher'), findsOneWidget);
    expect(key('vault-lock-cover'), findsNothing, reason: 'just confirmed: open');

    await tapKey(tester, 'vault-lock-delay');
    await tapKey(tester, 'vault-lock-delay-300');
    expect(find.text('After 5 minutes'), findsOneWidget);
    expect(prefs.saved?['vault.lock'], {
      'a': {'isEnabled': true, 'requireAfter': 300},
    });

    auth.succeeds = false;
    await tapKey(tester, 'vault-lock-switch');
    expect(find.text('Couldn’t confirm it’s you'), findsOneWidget);
    expect(find.text('The setting wasn’t changed.'), findsOneWidget);
    expect(prefs.saved?['vault.lock'], {
      'a': {'isEnabled': true, 'requireAfter': 300},
    });
    await closeApp(tester);
  });

  testWidgets('no passcode on the device: the switch is off and says why', (tester) async {
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      auth: FakeDeviceAuth(hasPasscode: false),
    );
    await openSettings(tester);
    await tapKey(tester, 'settings-vault-lock');
    expect(find.text('Set a passcode for this device in the Settings app to lock vaults.'), findsOneWidget);
    await closeApp(tester);
  });
}
