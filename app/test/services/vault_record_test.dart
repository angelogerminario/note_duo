// The vault list's model and its file: JSON both ways, entries a later app wrote, atomic saves.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';

import 'support.dart';

const builtIn = VaultRecord(id: 'a1', kind: VaultKind.builtIn, name: 'Vault', folderName: 'Vault');
const picked = VaultRecord(
  id: 'b2',
  kind: VaultKind.folder,
  name: 'Obsidian',
  bookmark: 'Ym0=',
  path: '/x/Obsidian',
);

void main() {
  test('records and lists round trip through JSON', () {
    final list = const VaultList().withCurrent(builtIn).withCurrent(picked);
    expect(list.currentId, 'b2');
    expect(list.current, picked);
    final back = VaultList.fromJson(jsonDecode(jsonEncode(list.toJson())) as Map<String, Object?>);
    expect(back, list);
    // A folder is read-only until a look at it says otherwise; the list keeps the answer.
    expect((picked.isReadOnly, builtIn.isReadOnly), (true, false));
    final edited = VaultRecord.fromJson(picked.copyWith(editable: true).toJson())!;
    expect(edited.isReadOnly, isFalse);
    expect(builtIn.toJson(), {'id': 'a1', 'kind': 'builtIn', 'name': 'Vault', 'folder': 'Vault'});
  });

  test('entries this version can’t use are dropped; an unknown current is forgotten', () {
    final list = VaultList.fromJson({
      'current': 'gone',
      'vaults': [
        builtIn.toJson(),
        {'id': 'c', 'kind': 'cloudKit', 'name': 'From a later app'},
        {'id': 'd', 'kind': 'folder', 'name': 'No bookmark'},
        {'id': 'e', 'kind': 'builtIn', 'name': 'No folder'},
        'junk',
      ],
    });
    expect(list.vaults, [builtIn]);
    expect(list.currentId, isNull);
  });

  test('withCurrent replaces by id, updated keeps the current, without forgets it', () {
    var list = const VaultList().withCurrent(builtIn).withCurrent(picked);
    list = list.withCurrent(builtIn.copyWith(name: 'Renamed'));
    expect(list.vaults.map((v) => v.name), ['Renamed', 'Obsidian']);
    expect(list.currentId, 'a1');
    list = list.updated(picked.copyWith(bookmark: 'fresh'));
    expect(list.byId('b2')!.bookmark, 'fresh');
    expect(list.currentId, 'a1');
    expect(list.updated(const VaultRecord(id: 'zz', kind: VaultKind.git, name: 'n', folderName: 'n')), list);
    expect(list.without('a1').currentId, isNull);
    expect(list.without('b2').currentId, 'a1');
  });

  test('ids are random and long enough to name a cache file', () {
    final ids = {for (var i = 0; i < 100; i++) VaultRecord.newId()};
    expect(ids, hasLength(100));
    expect(ids.every((id) => RegExp(r'^[0-9a-f]{32}$').hasMatch(id)), isTrue);
  });

  test('the file store: missing → empty, save → load, no temporary file left', () async {
    final dirs = await tempDirectories();
    final store = FileVaultRegistryStore('${dirs.support}/vaults.json');
    expect(await store.load(), VaultList.empty);
    final list = const VaultList().withCurrent(builtIn);
    await store.save(list);
    expect(await store.load(), list);
    expect(
      await Directory(dirs.support).list().map((e) => e.path.split(Platform.pathSeparator).last).toList(),
      ['vaults.json'],
    );
  });
}
