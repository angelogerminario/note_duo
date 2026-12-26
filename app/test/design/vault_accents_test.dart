// Each vault's picture in the vault's own accent, whichever vault is open (internal 1569): read
// from its folder, else as it was when last open here. Mock files in a temporary folder.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart' show MemoryFileSystem;

import '../bootstrap/support.dart';

Color _blue(Brightness b) => AccentColor.blue.primary(b)!;
Color _green(Brightness b) => AccentColor.green.primary(b)!;

VaultAccent _both(Color Function(Brightness) of) => (light: of(Brightness.light), dark: of(Brightness.dark));

void main() {
  group('a closed vault', () {
    late Directory root;
    late ProviderContainer app;
    const picked = VaultRecord(id: 'p', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');

    setUp(() async {
      root = await Directory.systemTemp.createTemp('accents');
      addTearDown(() => root.delete(recursive: true));
      app = ProviderContainer.test(
        overrides: [
          appDirectoriesProvider.overrideWith((ref) async => AppDirectories.under(root.path)),
          preferencesStoreProvider.overrideWith(
            (ref) async => MemoryPreferencesStore(
              const DevicePreferences().withValue(vaultAccentsPreference, {
                'a': _both(_green),
                'p': _both(_green),
              }).json,
            ),
          ),
        ],
      );
      await app.read(devicePreferencesProvider.future);
    });

    Future<void> look(Object bytesOrJson) async {
      final file = File('${root.path}/Documents/Alpha/.noteduo/appearance.json');
      await file.create(recursive: true);
      await file.writeAsBytes(bytesOrJson is List<int> ? bytesOrJson : utf8.encode(jsonEncode(bytesOrJson)));
    }

    Future<VaultAccent?> accent(VaultRecord record) async {
      app.listen(vaultAccentProvider(record), (_, _) {});
      await app.read(closedVaultLookProvider(record).future);
      return app.read(vaultAccentProvider(record));
    }

    test('its accent is the look’s in its folder', () async {
      await look({'accent': 'blue', 'version': 2});
      expect(await accent(vaultA), _both(_blue));
    });

    test('a look that can’t be read (encrypted): as when last open here', () async {
      await look([0, ...ascii.encode('GITCRYPT'), 0, 0xFF, 0xFE]);
      expect(await accent(vaultA), _both(_green));
    });

    test('a picked folder: as when last open here; never open here: not known', () async {
      expect(await accent(picked), _both(_green));
      expect(
        await accent(const VaultRecord(id: 'q', kind: VaultKind.folder, name: 'Q', bookmark: 'bm')),
        isNull,
      );
    });
  });

  testWidgets('switching: the list draws the closed vault in its own accent, the open one in its', (
    tester,
  ) async {
    const beta = VaultRecord(id: 'b', kind: VaultKind.folder, name: 'Beta', bookmark: 'bm');
    final host = FakeVaultHost();
    for (final (id, accent) in [('a', 'green'), ('b', 'blue')]) {
      final files = host.files[id] = MemoryFileSystem();
      await files.createFolder('.noteduo');
      await files.write('.noteduo/appearance.json', utf8.encode('{"accent": "$accent", "version": 2}'));
    }
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([vaultA, beta], 'b')));

    Future<void> list() async {
      await tester.tap(find.byKey(const Key('open-vaults')));
      await tester.pumpAndSettle();
    }

    Color drawn(String id) {
      final picture = find.descendant(of: find.byKey(Key('vault-$id')), matching: find.byType(Cat));
      return tester.widget<Cat>(picture).color;
    }

    await list();
    expect(drawn('b'), _blue(Brightness.light));
    await tester.tap(find.byKey(const Key('vault-a')));
    await tester.pumpAndSettle();
    await list();
    expect(drawn('a'), _green(Brightness.light));
    expect(drawn('b'), _blue(Brightness.light), reason: 'closed now, still its own');
    await closeApp(tester);
  });
}
