// The open vault and the vault list through the app's providers, on temporary folders. There
// is no built-in vault until the user makes one.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
    final container = appContainer(dirs, folders);
    addTearDown(container.dispose);
    return container;
  }

  Future<VaultSession?> session(ProviderContainer c) => c.read(openVaultProvider.future);
  OpenVault vaults(ProviderContainer c) => c.read(openVaultProvider.notifier);
  Future<VaultList> list(ProviderContainer c) => c.read(vaultRegistryProvider.future);

  Future<Map<String, Object?>> savedList() async =>
      jsonDecode(await File('${dirs.support}/vaults.json').readAsString()) as Map<String, Object?>;

  test('first launch: no vault, nothing open, nothing written', () async {
    final c = launch();
    expect(await session(c), isNull);
    expect((await list(c)).vaults, isEmpty);
    expect(await File('${dirs.support}/vaults.json').exists(), isFalse);
  });

  test('a new vault opens, is saved on the device and opens again at the next launch', () async {
    final first = launch();
    await session(first);
    await vaults(first).createBuiltIn('Notes');
    final opened = (await session(first))!;
    expect(opened.record.name, 'Notes');
    expect((await savedList())['current'], opened.record.id);
    first.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(opened.isClosed, isTrue);

    final second = launch();
    final again = (await session(second))!;
    expect(again.record, opened.record);
    expect(again.root, '${dirs.documents}/Notes');
  });

  test('switching opens the new vault, then closes the old one', () async {
    final c = launch();
    await session(c);
    await vaults(c).createBuiltIn('A');
    final a = (await session(c))!;
    await vaults(c).createBuiltIn('B');
    final b = (await session(c))!;
    expect(a.isClosed, isTrue);
    expect(b.isClosed, isFalse);
    expect((await list(c)).vaults.map((v) => v.name), ['A', 'B']);
    expect((await list(c)).currentId, b.record.id);

    await vaults(c).open(a.record);
    final a2 = (await session(c))!;
    expect(a2.record.id, a.record.id);
    expect(b.isClosed, isTrue);
    expect((await savedList())['current'], a.record.id);
  });

  test('a vault that fails to open leaves the open one as it is', () async {
    final c = launch();
    await session(c);
    await vaults(c).createBuiltIn('A');
    final a = (await session(c))!;
    const missing = VaultRecord(id: 'x', kind: VaultKind.builtIn, name: 'Gone', folderName: 'Gone');
    await expectLater(vaults(c).open(missing), throwsA(isA<VaultUnavailable>()));
    expect(await session(c), same(a));
    expect(a.isClosed, isFalse);
    expect((await list(c)).vaults.map((v) => v.name), ['A']);
    expect((await list(c)).currentId, a.record.id);
  });

  test('a picked folder is remembered; picking it again switches to the same entry', () async {
    final c = launch();
    await session(c);
    final picked = await tempFolder('Picked', {'Note.md': 'n'});
    folders.nextPick = picked;
    expect(await vaults(c).addFolder(), isTrue);
    final first = (await session(c))!;
    expect(first.readOnly, isFalse);
    expect((await list(c)).vaults.single.isReadOnly, isFalse, reason: 'the list says it too');
    await vaults(c).createBuiltIn('Mine');
    await vaults(c).addFolder();
    expect((await session(c))!.record.id, first.record.id);
    expect((await list(c)).vaults.map((v) => v.name), ['Picked', 'Mine']);

    folders.nextPick = null; // cancelled
    expect(await vaults(c).addFolder(), isFalse);
    expect((await session(c))!.record.id, first.record.id);
  });

  test('forget keeps the open vault; a forgotten one keeps its files and loses its cache', () async {
    final c = launch();
    await session(c);
    await vaults(c).createBuiltIn('A');
    final a = (await session(c))!.record;
    await vaults(c).createBuiltIn('B');
    final b = (await session(c))!.record;
    await vaults(c).forget(b);
    expect((await list(c)).vaults.map((v) => v.name), ['A', 'B']);
    await vaults(c).forget(a);
    expect((await list(c)).vaults.map((v) => v.name), ['B']);
    expect(await Directory('${dirs.documents}/A').exists(), isTrue);
    expect(await File(dirs.indexPath(a.id)).exists(), isFalse);
    expect((await savedList())['vaults'], hasLength(1));
  });

  test('a vault that can’t be reached at launch is an error; forgetting it goes back to the '
      'first-launch choice', () async {
    final first = launch();
    await session(first);
    await vaults(first).createBuiltIn('A');
    final a = (await session(first))!.record;
    first.dispose();
    await Directory('${dirs.documents}/A').delete(recursive: true);

    final c = launch();
    await expectLater(session(c), throwsA(isA<VaultUnavailable>()));
    expect(c.read(openVaultProvider).hasError, isTrue);
    expect((await list(c)).currentId, a.id); // kept: it opens again once the folder is back
    await vaults(c).forget(a);
    expect(c.read(openVaultProvider), const AsyncData<VaultSession?>(null));
    expect((await list(c)).vaults, isEmpty);
  });

  test('an unreadable vault list is moved aside and the app starts empty', () async {
    await File('${dirs.support}/vaults.json').writeAsString('{not json');
    final c = launch();
    expect(await session(c), isNull);
    expect(await File('${dirs.support}/vaults.json.unreadable').exists(), isTrue);
  });
}
