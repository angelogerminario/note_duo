// Settings' state: the device's preferences (the appearance) in Application Support, and the
// open vault's folders in its `.noteduo/vault.json` — never written in a read-only vault (a
// folder picked in Files). Mock files only, in temporary folders and in memory.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/dot_grid.dart' show BoardGrid;
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

/// A vault in memory, opened as [kind] (a picked folder is read-only).
Future<(VaultSession, MemoryFileSystem)> _session(VaultKind kind) async {
  final fs = MemoryFileSystem();
  await fs.write('Note.md', utf8.encode('# Note'));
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

  final VaultSession session;

  @override
  Future<VaultSession?> build() async => session;
}

void main() {
  group('device preferences', () {
    test('the file keeps what it does not know; an unreadable one is none', () async {
      final dirs = await tempDirectories();
      final store = FilePreferencesStore('${dirs.support}/preferences.json');
      expect(await store.load(), isNull);
      await store.save({'colorScheme': 'rose', 'later': 1});
      expect(await store.load(), {'colorScheme': 'rose', 'later': 1});
      final prefs = DevicePreferences.saved(
        (await store.load())!,
      ).withValue(PageWidth.preference, PageWidth.large);
      expect(prefs.json, {'colorScheme': 'rose', 'later': 1, 'note.pageWidth': 'large'});
      await File(store.path).writeAsString('{not json');
      expect(await store.load(), isNull);
    });

    test('the appearance is kept for the next launch', () async {
      final dirs = await tempDirectories();
      final first = ProviderContainer.test(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs)],
      );
      await first.read(devicePreferencesProvider.future);
      expect(first.read(appearanceProvider), const ThemeOptions());
      first.read(appearanceProvider.notifier)
        ..change((o) => o.copyWith(mode: AppearanceMode.dark))
        ..change((o) => o.copyWith(accent: AccentColor.violet, size: SizeChoice.desktop));
      await first.read(devicePreferencesProvider.notifier).flush();

      final relaunch = ProviderContainer.test(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs)],
      );
      await relaunch.read(devicePreferencesProvider.future);
      const chosen = ThemeOptions(
        mode: AppearanceMode.dark,
        accent: AccentColor.violet,
        size: SizeChoice.desktop,
      );
      expect(relaunch.read(appearanceProvider), chosen);
      final saved = jsonDecode(await File('${dirs.support}/preferences.json').readAsString());
      expect(saved, {'appearance.theme': chosen.toJson()});
    });

    test(
      'a mode and an accent saved by an earlier version carry over; its base does not (the look is new)',
      () async {
        final dirs = await tempDirectories();
        await File(
          '${dirs.support}/preferences.json',
        ).writeAsString(jsonEncode({'appearanceMode': 'dark', 'colorScheme': 'rose'}));
        final container = ProviderContainer.test(
          overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs)],
        );
        await container.read(devicePreferencesProvider.future);
        expect(
          container.read(appearanceProvider),
          const ThemeOptions(mode: AppearanceMode.dark, accent: AccentColor.rose),
        );
        await File('${dirs.support}/preferences.json').writeAsString(jsonEncode({'colorScheme': 'zinc'}));
        final zinc = ProviderContainer.test(
          overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs)],
        );
        await zinc.read(devicePreferencesProvider.future);
        expect(zinc.read(appearanceProvider), const ThemeOptions());
      },
    );

    test('without app folders the appearance still changes, in memory', () async {
      final container = ProviderContainer.test(
        overrides: [
          preferencesStoreProvider.overrideWith((ref) async => throw const FileSystemException('none')),
        ],
      );
      await container.read(devicePreferencesProvider.future);
      container.read(appearanceProvider.notifier).change((o) => o.copyWith(mode: AppearanceMode.light));
      await pumpEventQueue();
      expect(container.read(appearanceProvider).mode, AppearanceMode.light);
    });

    test('custom colors: the newest first, a refined one replaced, eight kept', () {
      var colors = const DevicePreferences().get(customColorsPreference);
      expect(colors, isEmpty);
      for (var i = 0; i < 9; i++) {
        colors = withCustomColor(colors, '#00000$i');
      }
      expect(colors, hasLength(maxCustomColors));
      expect(colors.first, '#000008');
      expect(colors, isNot(contains('#000000')), reason: 'the oldest dropped');
      // Picked again: moved to the front, not repeated.
      colors = withCustomColor(colors, '#000003');
      expect(colors.take(2), ['#000003', '#000008']);
      expect(colors.where((c) => c == '#000003'), hasLength(1));
      // Refined while picking: the color a moment before goes.
      final refined = withCustomColor(colors, '#ABCDEF', replacing: '#000003');
      expect(refined.take(2), ['#ABCDEF', '#000008']);
      final saved = const DevicePreferences().withValue(customColorsPreference, refined);
      expect(DevicePreferences(saved.json).get(customColorsPreference), refined);
    });

    test("the old names of keys move to their owners' names; others are kept (internal 1263)", () {
      final moved = DevicePreferences.saved({
        'canvasGrid': 'lines',
        'foldedSections': ['files'],
        'vaultLock': {'a': <String, Object?>{}},
        'colorScheme': 'rose',
        'later': 1,
      });
      expect(moved.json, {
        'canvas.grid': 'lines',
        'sidebar.folded': ['files'],
        'vault.lock': {'a': <String, Object?>{}},
        'colorScheme': 'rose',
        'later': 1,
      });
      expect(moved.get(BoardGrid.preference), BoardGrid.lines);
      expect(DevicePreferences.saved({'canvasGrid': 'lines', 'canvas.grid': 'none'}).json, {
        'canvas.grid': 'none',
      }, reason: 'a key written since wins');
    });

    test('a setting watched is told only of its own changes', () async {
      final container = ProviderContainer(
        overrides: [preferencesStoreProvider.overrideWith((_) async => MemoryPreferencesStore())],
      );
      addTearDown(container.dispose);
      await container.read(devicePreferencesProvider.future);
      final grids = <BoardGrid>[];
      container.listen(BoardGrid.preference.provider, (_, next) => grids.add(next));
      final prefs = container.read(devicePreferencesProvider.notifier);
      await prefs.set(PageWidth.preference, PageWidth.large);
      await prefs.set(customColorsPreference, ['#112233']);
      await prefs.set(BoardGrid.preference, BoardGrid.none);
      expect(grids, [BoardGrid.none]);
    });

    test('preferences are equal by value, whatever the order of their keys', () {
      const a = DevicePreferences({
        'appearanceMode': 'dark',
        'foldedSections': ['a', 'b'],
        'theme': {'radius': 1, 'name': 'x'},
      });
      const b = DevicePreferences({
        'theme': {'name': 'x', 'radius': 1},
        'foldedSections': ['a', 'b'],
        'appearanceMode': 'dark',
      });
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(const DevicePreferences({'appearanceMode': 'light'})));
    });

    test('a save is whole or nothing, and leaves no temporary file', () async {
      final dirs = await tempDirectories();
      final path = '${dirs.support}/deep/folder/file.json';
      await Future.wait([for (var i = 0; i < 8; i++) writeFileAtomically(path, '{"n": $i}')]);
      expect(jsonDecode(await File(path).readAsString()), isA<Map<String, Object?>>());
      expect(Directory('${dirs.support}/deep/folder').listSync(), hasLength(1));
    });
  });

  test('About shows the version and when it was built, in local time', () {
    expect(describeBuild(version: '', stamp: ''), 'Development build');
    expect(describeBuild(version: '0.1.0', stamp: ''), '0.1.0 · Development build');
    final built = DateTime.utc(2026, 11, 23, 14, 5).toLocal();
    final hhmm = '${built.hour.toString().padLeft(2, '0')}:${built.minute.toString().padLeft(2, '0')}';
    expect(describeBuild(version: '0.1.0', stamp: '202611231405'), '0.1.0 · ${built.day} Nov 2026, $hhmm');
    expect(buildTime('202611231405'), DateTime.utc(2026, 11, 23, 14, 5));
    expect(buildTime('202613011200'), isNull, reason: 'no 13th month');
    expect(buildTime('20261123'), isNull);
    expect(describeBuild(version: '0.1.0', stamp: 'abc'), '0.1.0 (abc)');
  });

  group('vault folders', () {
    test('saved to vault.json; new notes go to the new folder', () async {
      final (session, fs) = await _session(VaultKind.builtIn);
      final container = ProviderContainer.test(
        overrides: [openVaultProvider.overrideWith(() => _Open(session))],
      );
      await container.read(openVaultProvider.future);
      await container
          .read(vaultConfigProvider.notifier)
          .change((c) => c.withFolders(newNoteFolder: 'Inbox/', attachmentFolder: 'files'));
      expect(container.read(vaultConfigProvider)?.newNoteFolder, 'Inbox');
      final stored = (await session.vault.readMetadata('vault'))! as Map<String, Object?>;
      expect(stored['newNoteFolder'], 'Inbox');
      expect(stored['attachmentFolder'], 'files');
      final created = await container.read(noteActionsProvider)!.createNote(title: 'Idea');
      expect(created, VaultPath('Inbox/Idea.md'));
      expect(await fs.stat('Inbox/Idea.md'), isNotNull);
    });

    test('a read-only vault shows its folders and writes nothing', () async {
      final (session, fs) = await _session(VaultKind.folder);
      final container = ProviderContainer.test(
        overrides: [openVaultProvider.overrideWith(() => _Open(session))],
      );
      await container.read(openVaultProvider.future);
      expect(container.read(vaultConfigProvider), const VaultConfig());
      await expectLater(
        container.read(vaultConfigProvider.notifier).change((c) => c.withFolders(newNoteFolder: 'X')),
        throwsA(isA<VaultReadOnly>()),
      );
      expect(container.read(vaultConfigProvider)?.newNoteFolder, '');
      expect(await fs.stat('.noteduo'), isNull, reason: 'no .noteduo in a picked folder');
    });
  });
}
