// The theme in the vault (FILE_FORMATS.md "Appearance"): the look (mode, base, accent) is kept
// in `.noteduo/appearance.json`, so every device opening the vault shows it; the size stays
// the device's; a picked (read-only) folder's look is shown, never written. Mock files only,
// in memory.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

/// A vault in memory holding [files], opened as [kind] (a picked folder is read-only).
Future<(VaultSession, MemoryFileSystem)> _session(
  VaultKind kind, {
  Map<String, Object?> files = const {},
}) async {
  final fs = MemoryFileSystem();
  await fs.write('Note.md', utf8.encode('# Note'));
  await fs.createFolder('.noteduo');
  for (final MapEntry(:key, :value) in files.entries) {
    await fs.write(key, utf8.encode(jsonEncode(value)));
  }
  final vault = Vault(kind == VaultKind.folder ? ReadOnlyFileSystem(fs) : fs);
  final index = InlineIndexRunner.inMemory();
  final indexer = VaultIndexer(vault, index);
  await indexer.start();
  addTearDown(indexer.stop);
  final record = VaultRecord(id: 'a', kind: kind, name: 'Alpha', folderName: 'Alpha', bookmark: 'bm');
  final session = VaultSession(
    record: record,
    root: '/memory/Alpha',
    vault: vault,
    config: const VaultConfig(),
    index: index,
    indexer: indexer,
  );
  return (session, fs);
}

class _Open extends OpenVault {
  _Open(this.session);

  final VaultSession? session;

  @override
  Future<VaultSession?> build() async => session;
}

/// Preferences read slowly: the vault's look comes first.
final class _SlowStore implements PreferencesStore {
  _SlowStore(Map<String, Object?> saved) : memory = MemoryPreferencesStore(saved);

  final MemoryPreferencesStore memory;

  @override
  Future<Map<String, Object?>?> load() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return memory.load();
  }

  @override
  Future<void> save(Map<String, Object?> json) => memory.save(json);
}

/// The app's providers on [session] and a device's preferences in [store], all read.
Future<ProviderContainer> _app(VaultSession? session, MemoryPreferencesStore store) async {
  final container = ProviderContainer.test(
    overrides: [
      openVaultProvider.overrideWith(() => _Open(session)),
      preferencesStoreProvider.overrideWith((ref) async => store),
    ],
  );
  await container.read(openVaultProvider.future);
  await container.read(devicePreferencesProvider.future);
  container.listen(appearanceProvider, (_, _) {});
  await container.read(vaultAppearanceProvider.future);
  return container;
}

Future<void> _settle(ProviderContainer container) async {
  await pumpEventQueue();
  await container.read(devicePreferencesProvider.notifier).flush();
}

const _file = '.noteduo/appearance.json';

void main() {
  test('a change keeps the look in the vault, the whole on the device', () async {
    final (session, _) = await _session(VaultKind.builtIn);
    final store = MemoryPreferencesStore();
    final container = await _app(session, store);
    container
        .read(appearanceProvider.notifier)
        .change(
          (o) => o.copyWith(mode: AppearanceMode.dark, accent: AccentColor.blue, size: SizeChoice.desktop),
        );
    await _settle(container);
    expect(await session.vault.readMetadata('appearance'), {
      'accent': 'blue',
      'mode': 'dark',
      'version': 2,
    }, reason: 'no size: it is the device\'s');
    const chosen = ThemeOptions(
      mode: AppearanceMode.dark,
      accent: AccentColor.blue,
      size: SizeChoice.desktop,
    );
    expect(container.read(appearanceProvider), chosen);
    expect(store.saved?['appearance.theme'], chosen.toJson());
  });

  test(
    'another device\'s look shows here, with this device\'s size, and is kept for the next launch',
    () async {
      final (session, _) = await _session(
        VaultKind.builtIn,
        files: {
          _file: {'accent': 'green', 'base': 'zinc', 'mode': 'light', 'version': 1, 'later': 'kept'},
        },
      );
      final store = MemoryPreferencesStore({
        'theme': const ThemeOptions(accent: AccentColor.red, size: SizeChoice.touch).toJson(),
      });
      final container = await _app(session, store);
      const theirs = ThemeOptions(
        mode: AppearanceMode.light,
        accent: AccentColor.green,
        size: SizeChoice.touch,
      );
      expect(container.read(appearanceProvider), theirs);
      await _settle(container);
      expect(store.saved?['appearance.theme'], theirs.toJson(), reason: 'the next launch starts with it');

      container.read(appearanceProvider.notifier).change((o) => o.copyWith(accent: AccentColor.violet));
      await _settle(container);
      final saved = (await session.vault.readMetadata('appearance'))! as Map<String, Object?>;
      expect(saved['accent'], 'violet');
      expect(saved['later'], 'kept', reason: 'keys it does not know stay');
    },
  );

  test('a look read before the device\'s preferences keeps the device\'s size', () async {
    final (session, _) = await _session(
      VaultKind.builtIn,
      files: {
        _file: {'accent': 'blue', 'mode': 'dark', 'version': 1},
      },
    );
    final store = _SlowStore({'theme': const ThemeOptions(size: SizeChoice.desktop).toJson()});
    final container = ProviderContainer.test(
      overrides: [
        openVaultProvider.overrideWith(() => _Open(session)),
        preferencesStoreProvider.overrideWith((ref) async => store),
      ],
    );
    container.listen(appearanceProvider, (_, _) {});
    await container.read(vaultAppearanceProvider.future);
    expect(container.read(appearanceProvider).accent, AccentColor.blue, reason: 'the look, prefs unread');
    await container.read(devicePreferencesProvider.future);
    await _settle(container);
    const both = ThemeOptions(mode: AppearanceMode.dark, accent: AccentColor.blue, size: SizeChoice.desktop);
    expect(container.read(appearanceProvider), both);
    expect(
      store.memory.saved?['appearance.theme'],
      both.toJson(),
      reason: 'the size not reset by the early copy',
    );
  });

  test('the file changing (a sync, another app) changes the look', () async {
    final (session, fs) = await _session(VaultKind.builtIn);
    session.vault.startWatching();
    addTearDown(session.vault.stopWatching);
    final container = await _app(session, MemoryPreferencesStore());
    expect(container.read(appearanceProvider), const ThemeOptions());
    await fs.write(_file, utf8.encode(jsonEncode({'accent': 'orange', 'mode': 'dark', 'version': 1})));
    await session.vault.pollNow();
    const dark = ThemeOptions(mode: AppearanceMode.dark, accent: AccentColor.orange);
    // In real time: the watcher, the read, the provider; slower on a busy machine, so up to 5 s.
    for (var i = 0; i < 100 && container.read(appearanceProvider) != dark; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(container.read(appearanceProvider), dark, reason: 'a missing base is the default');
  });

  test(
    'a vault without a look shows the default, not the last vault\'s, and gets none written (internal 1219)',
    () async {
      final (session, fs) = await _session(VaultKind.builtIn);
      // The last vault's look, kept on the device, with the device's own size.
      const last = ThemeOptions(mode: AppearanceMode.dark, accent: AccentColor.rose, size: SizeChoice.touch);
      final store = MemoryPreferencesStore({'theme': last.toJson()});
      final container = await _app(session, store);
      expect(container.read(appearanceProvider), const ThemeOptions(size: SizeChoice.touch));
      await _settle(container);
      expect(await fs.stat(_file), isNull, reason: 'nothing written on its own');
      expect(
        store.saved?['appearance.theme'],
        const ThemeOptions(size: SizeChoice.touch).toJson(),
        reason: 'the next launch starts with the look this vault shows',
      );
    },
  );

  test('a read-only folder\'s look shows; a change holds here and writes nothing', () async {
    final look = {'accent': 'yellow', 'base': 'stone', 'mode': 'light', 'version': 1};
    final (session, fs) = await _session(VaultKind.folder, files: {_file: look});
    final container = await _app(session, MemoryPreferencesStore());
    expect(container.read(appearanceProvider).accent, AccentColor.yellow);
    container.read(appearanceProvider.notifier).change((o) => o.copyWith(accent: AccentColor.blue));
    await _settle(container);
    expect(container.read(appearanceProvider).accent, AccentColor.blue);
    expect(jsonDecode(utf8.decode(await fs.read(_file))), look, reason: 'the folder unchanged');
  });

  test('without a vault the look is the device\'s alone', () async {
    final store = MemoryPreferencesStore();
    final container = await _app(null, store);
    container.read(appearanceProvider.notifier).change((o) => o.copyWith(accent: AccentColor.green));
    await _settle(container);
    expect(container.read(appearanceProvider).accent, AccentColor.green);
    expect(store.saved?['appearance.theme'], const ThemeOptions(accent: AccentColor.green).toJson());
  });
}
