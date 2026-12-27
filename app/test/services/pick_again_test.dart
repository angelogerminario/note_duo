// Folders picked a second time: a vault whose bookmark doesn't open any more, the same folder under
// another name, another folder in a vault's old place. The app's providers on temporary folders.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart' show MemoryVaultKeyStore;
import 'package:note_duo/platform/folder_access.dart';
import 'package:note_duo/services/services.dart';

import 'support.dart';

void main() {
  late AppDirectories dirs;
  late FakeFolderAccess folders;

  setUp(() async {
    dirs = await tempDirectories();
    folders = FakeFolderAccess();
  });

  ProviderContainer launch() {
    final container = ProviderContainer(
      overrides: [
        appDirectoriesProvider.overrideWith((ref) async => dirs),
        folderAccessProvider.overrideWithValue(folders),
        vaultKeyStoreProvider.overrideWithValue(MemoryVaultKeyStore()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<VaultSession?> session(ProviderContainer c) => c.read(openVaultProvider.future);
  OpenVault vaults(ProviderContainer c) => c.read(openVaultProvider.notifier);

  /// The list as it is on the disk.
  Future<VaultList> saved() async => VaultList.fromJson(
    jsonDecode(await File('${dirs.support}/vaults.json').readAsString()) as Map<String, Object?>,
  );

  Future<void> quit(ProviderContainer c) async {
    c.dispose();
    await Future<void>.delayed(Duration.zero);
  }

  /// [path] added as a vault, then the app quit. Picks make other bookmarks from here on.
  Future<VaultRecord> added(String path) async {
    final c = launch();
    await session(c);
    folders.nextPick = path;
    await vaults(c).addFolder();
    final record = (await session(c))!.record;
    await quit(c);
    folders.mark = 'new';
    return record;
  }

  test('a vault whose bookmark is dead opens once its folder is picked again, as the same vault', () async {
    final path = await tempFolder('Notes', {'Note.md': 'n'});
    final before = await added(path);
    folders.dead.add(before.bookmark!);

    final c = launch();
    await expectLater(session(c), throwsA(isA<FolderUnavailable>()));
    const lock = VaultLockSettings(isEnabled: true);
    await c.read(devicePreferencesProvider.future);
    await c.read(devicePreferencesProvider.notifier).change((p) => p.withVaultLock(before.id, lock));
    expect(await vaults(c).addFolder(), isTrue);

    final after = (await session(c))!;
    expect(after.record.id, before.id);
    expect(after.indexPath, dirs.indexPath(before.id));
    expect((await c.read(devicePreferencesProvider.future)).vaultLock(before.id), lock);
    expect(c.read(addedVaultProvider), isNull, reason: 'not a new vault: it isn’t asked for a color');
    expect(await saved(), VaultList([before.copyWith(bookmark: 'new:$path')], before.id));
    expect(await filesUnder(path), contains('Note.md'));
    await quit(c);

    expect((await session(launch()))!.record.id, before.id, reason: 'the next launch has the new bookmark');
  });

  test('the same with another vault open', () async {
    final path = await tempFolder('Notes', {'Note.md': 'n'});
    final before = await added(path);
    final c = launch();
    await session(c);
    await vaults(c).createBuiltIn('Mine');
    folders.dead.add(before.bookmark!);
    await expectLater(vaults(c).open(before), throwsA(isA<FolderUnavailable>()));
    await vaults(c).addFolder();
    expect((await session(c))!.record.id, before.id);
    expect((await saved()).byId(before.id)!.bookmark, 'new:$path');
    expect((await saved()).vaults.map((v) => v.name), ['Notes', 'Mine']);
  });

  test('an encrypted one keeps the new bookmark while it waits for its key', () async {
    final path = await tempFolder('Secret', {
      'Note.md': 'n',
      '.noteduo/encryption.json': '{"keyFingerprint":"${'ab' * 32}"}',
    });
    final before = VaultRecord(
      id: 'a',
      kind: VaultKind.folder,
      name: 'Secret',
      bookmark: 'bm:$path',
      path: path,
    );
    await FileVaultRegistryStore('${dirs.support}/vaults.json').save(VaultList([before], 'a'));
    folders
      ..dead.add(before.bookmark!)
      ..mark = 'new'
      ..nextPick = path;
    final c = launch();
    await expectLater(session(c), throwsA(isA<FolderUnavailable>()));
    await vaults(c).addFolder();
    expect(c.read(openVaultProvider).error, isA<VaultLocked>());
    expect((await saved()).vaults.single.bookmark, 'new:$path');
  });

  test('the same folder written another way isn’t listed twice', () async {
    final path = await tempFolder('Notes', {'Note.md': 'n'});
    final before = await added(path);
    final c = launch();
    await session(c);
    await vaults(c).createBuiltIn('Mine');
    final mine = (await session(c))!.record;
    final link = '${File(path).parent.path}/Link', capitals = '${File(path).parent.path}/NOTES';
    if (!Platform.isWindows) await Link(link).create(path);
    for (final way in [
      '$path/',
      if (!Platform.isWindows) link,
      // A disk that ignores case (a Mac's, a Windows one).
      if (await Directory(capitals).exists()) capitals,
    ]) {
      folders.nextPick = way;
      await vaults(c).addFolder();
      expect((await session(c))!.record.id, before.id, reason: way);
      expect((await saved()).vaults, hasLength(2), reason: way);
      await vaults(c).open(mine);
    }
  });

  test('another folder is a vault of its own, and the dead one stays as it was', () async {
    final before = await added(await tempFolder('Notes', {'Note.md': 'n'}));
    folders.dead.add(before.bookmark!);
    final c = launch();
    await expectLater(session(c), throwsA(isA<FolderUnavailable>()));

    folders.nextPick = null; // cancelled
    expect(await vaults(c).addFolder(), isFalse);
    expect((await saved()).vaults, [before]);

    final other = await tempFolder('Notes', {'Other.md': 'o'}); // the same name, elsewhere
    folders.nextPick = other;
    await vaults(c).addFolder();
    final opened = (await session(c))!;
    expect(opened.root, other);
    expect((await saved()).vaults, [before, opened.record]);
    expect(opened.record.id, isNot(before.id));
  });

  test('another folder in the place a vault’s was moved from is a vault of its own', () async {
    final path = await tempFolder('Notes', {'Note.md': 'n'});
    final before = await added(path);
    final c = launch();
    await session(c);
    await vaults(c).createBuiltIn('Mine');
    await Directory(path).rename('$path moved');
    folders.moved[before.bookmark!] = '$path moved';
    await Directory(path).create();

    await vaults(c).addFolder();
    final opened = (await session(c))!;
    expect(opened.root, path, reason: 'the folder picked, not the one moved');
    expect(opened.record.id, isNot(before.id));
    expect((await saved()).byId(before.id), before);
    expect(folders.opened.where((p) => p == '$path moved'), hasLength(1));
    expect(folders.released, contains('$path moved'));
  });

  test('a vault that can’t be reached can leave the list, and its files are never deleted', () async {
    final path = await tempFolder('Notes', {'Note.md': 'n'});
    final before = await added(path);
    folders.dead.add(before.bookmark!);
    final files = await filesUnder(path);
    final c = launch();
    await expectLater(session(c), throwsA(isA<FolderUnavailable>()));
    await expectLater(vaults(c).forget(before, deleteFiles: true), throwsA(isA<FolderUnavailable>()));
    expect((await saved()).vaults, [before]);
    expect(await vaults(c).forget(before), isTrue);
    expect(await filesUnder(path), files);
    await vaults(c).addFolder();
    expect((await session(c))!.root, path);
  });
}
