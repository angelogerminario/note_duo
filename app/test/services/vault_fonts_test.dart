// The fonts a vault brings: loaded under their own names, never under one of the app's or the device's, and
// never by the hundred megabytes.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

class _Open extends OpenVault {
  _Open(this.session);

  final VaultSession session;

  @override
  Future<VaultSession?> build() async => session;
}

void main() {
  test('a font named as one of the app’s, or too big, is not loaded', () async {
    final fs = MemoryFileSystem();
    await fs.createFolder('.noteduo/fonts');
    Future<void> font(String name, [int size = 8]) => fs.write('.noteduo/fonts/$name', Uint8List(size));
    for (final name in ['Pacifico-400.ttf', 'inter-400.ttf', 'geistmono-400.ttf', '.SF UI-400.ttf']) {
      await font(name);
    }
    await font('CupertinoSystemText-400.ttf');
    await font('Huge-400.ttf', (32 << 20) + 1);
    final vault = Vault(fs);
    final index = InlineIndexRunner.inMemory();
    final session = VaultSession(
      record: const VaultRecord(
        id: 'a',
        kind: VaultKind.folder,
        name: 'Alpha',
        folderName: 'Alpha',
        bookmark: 'bm',
      ),
      root: '/memory/Alpha',
      vault: vault,
      config: const VaultConfig(),
      index: index,
      indexer: VaultIndexer(vault, index),
    );
    final loaded = <String>[];
    final container = ProviderContainer(
      overrides: [
        openVaultProvider.overrideWith(() => _Open(session)),
        fontRegisterProvider.overrideWithValue((family, files) async => loaded.add(family)),
      ],
    );
    addTearDown(container.dispose);
    await container.read(openVaultProvider.future);
    container.listen(vaultFontsProvider, (_, _) {});
    expect(await container.read(vaultFontsProvider.future), {'Pacifico'});
    expect(loaded, ['Pacifico']);
  });
}
