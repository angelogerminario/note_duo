// LocalVaultHost on real folders (temporary ones) with the real index in a worker isolate.
// Built-in, picked and unreachable folders; index caches outside the vault, picked folders
// edited in place, the developer option's mock notes.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/services/test_vault.dart' show testVaultFiles;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

void main() {
  late AppDirectories dirs;
  late FakeFolderAccess folders;
  late LocalVaultHost host;

  setUp(() async {
    dirs = await tempDirectories();
    folders = FakeFolderAccess();
    host = LocalVaultHost(dirs: dirs, folders: folders, testFiles: () async => _bundled);
  });

  Future<VaultSession> openAndScan(VaultRecord record) async {
    final session = await host.open(record);
    addTearDown(session.close);
    await session.indexer.scan(); // after the first scan
    return session;
  }

  test('a built-in vault is a new folder in Documents with a unique name', () async {
    final a = await host.createBuiltIn('Vault');
    final b = await host.createBuiltIn(' Vault ');
    expect([a.folderName, b.folderName], ['Vault', 'Vault 2']);
    expect([a.name, b.name], ['Vault', 'Vault 2']);
    expect(a.id, isNot(b.id));
    expect(a.kind, VaultKind.builtIn);
    for (final r in [a, b]) {
      expect(await Directory('${dirs.documents}/${r.folderName}').list().isEmpty, isTrue);
    }
    for (final bad in ['', '.hidden', 'a/b']) {
      await expectLater(host.createBuiltIn(bad), throwsA(isA<VaultInvalidName>()));
    }
  });

  test('a vault opens after the system emptied the caches', () async {
    final record = await host.createBuiltIn('Notes');
    await Directory(dirs.caches).delete(recursive: true);
    final session = await openAndScan(record);
    expect(await File(dirs.indexPath(record.id)).exists(), isTrue);
    await session.close();
  });

  test('opening a built-in vault bootstraps it; its index lives in Caches, not in the vault', () async {
    final record = await host.createBuiltIn('Notes');
    final root = '${dirs.documents}/Notes';
    await File('$root/Plan.md').writeAsString('# Plan\n[[Ideas]] #todo');
    final session = await openAndScan(record);
    expect(session.readOnly, isFalse);
    expect(session.root, root);
    expect(await session.index.allIndexedPaths(), [VaultPath('Plan.md')]);
    expect(await File('$root/.noteduo/vault.json').exists(), isTrue);
    expect(await File(dirs.indexPath(record.id)).exists(), isTrue);
    expect(await filesUnder(root), [WritingGuide.path.value, '.noteduo/vault.json', 'Plan.md']);
    await session.close();
    expect(session.isClosed, isTrue);
    expect(session.vault.isWatching, isFalse);
    await expectLater(session.index.stamps(), throwsA(isA<StateError>()));
  });

  test('deleting a vault’s files takes its folder, never one that holds something else', () async {
    final gone = await host.createBuiltIn('Gone'), kept = await host.createBuiltIn('Kept');
    await File('${dirs.documents}/Gone/A.md').writeAsString('a');
    await host.deleteFiles(gone, others: [kept]);
    expect(await Directory('${dirs.documents}/Gone').exists(), isFalse);
    expect(await Directory('${dirs.documents}/Kept').exists(), isTrue);

    VaultRecord picked(String path) =>
        VaultRecord(id: 'p', name: 'Picked', kind: VaultKind.folder, path: path, bookmark: 'bm:$path');
    // It holds another vault, or the app's own folder.
    await expectLater(host.deleteFiles(picked(dirs.documents), others: []), throwsA(isA<VaultUnavailable>()));
    final outer = '${dirs.caches}/Outer';
    await Directory('$outer/Inner').create(recursive: true);
    final inner = VaultRecord(
      id: 'i',
      name: 'Inner',
      kind: VaultKind.folder,
      path: '$outer/Inner',
      bookmark: 'bm:$outer/Inner',
    );
    await expectLater(host.deleteFiles(picked(outer), others: [inner]), throwsA(isA<VaultUnavailable>()));
    expect(await Directory('$outer/Inner').exists(), isTrue);
    // Its link in place of the folder is followed, not fooled by.
    await Link('${dirs.caches}/Link').create(outer);
    await expectLater(
      host.deleteFiles(picked('${dirs.caches}/Link'), others: [inner]),
      throwsA(isA<VaultUnavailable>()),
    );
    await host.deleteFiles(picked(outer), others: [kept]);
    expect(await Directory(outer).exists(), isFalse);
    expect(folders.released, hasLength(4));
  });

  test('a new vault has the look it is made with', () async {
    final record = await host.createBuiltIn('Green', look: {'accent': 'green'});
    final session = await host.open(record);
    expect(await session.vault.readMetadata('appearance'), {'accent': 'green'});
    await session.close();
  });

  test('the developer option fills a new vault with the test vault', () async {
    final record = await host.createBuiltIn('Mock', mockNotes: true);
    final root = '${dirs.documents}/Mock';
    final now = DateTime.now();
    final files = testVaultFiles(DateTime(now.year, now.month, now.day), _bundled).keys;
    final onDisk = (await filesUnder(root)).toSet();
    expect(onDisk, containsAll(files));
    final session = await openAndScan(record);
    final shown = files.where((p) => !p.split('/').last.startsWith('.'));
    expect((await session.index.allIndexedPaths()).length, shown.length);
    expect(await session.index.search('stamps'), isNotEmpty);
    final trash = await session.vault.trashed();
    expect(trash.map((t) => t.from?.value), ['Projects/Old plan.md', 'Recipes/Burnt toast.md']);
    expect(await File('$root/Start here.md').readAsString(), contains(RegExp(r'\d{4}-\d\d-\d\d')));
  });

  test(
    'a picked folder is edited in place: only the vault’s settings and the writing guide are added to it',
    () async {
      final root = await tempFolder('Plain', {'Note.md': '# Note', '.obsidian/app.json': '{}'});
      folders.nextPick = root;
      final session = await openAndScan((await host.pickFolder())!);
      expect((session.readOnly, session.record.isReadOnly), (false, false));
      expect(
        await filesUnder(root),
        unorderedEquals([WritingGuide.path.value, '.noteduo/vault.json', '.obsidian/app.json', 'Note.md']),
      );
      await session.vault.writeText(VaultPath('New.md'), 'x');
      expect(await File('$root/New.md').readAsString(), 'x');
      expect(await File('$root/Note.md').readAsString(), '# Note');
      // Encrypting a folder other apps read isn't offered.
      expect(session.encryption!.fixed, isTrue);
    },
  );

  test('a picked folder with a git repository is edited too, its .git left alone', () async {
    final root = await tempFolder('Repo', {'Note.md': '# Note', '.git/HEAD': 'ref'});
    folders.nextPick = root;
    final session = await openAndScan((await host.pickFolder())!);
    expect(session.readOnly, isFalse);
    await session.vault.writeText(VaultPath('Note.md'), 'edited');
    expect(await File('$root/Note.md').readAsString(), 'edited');
    expect(
      await filesUnder(root),
      unorderedEquals([WritingGuide.path.value, '.git/HEAD', '.noteduo/vault.json', 'Note.md']),
    );
    expect(await File('$root/.git/HEAD').readAsString(), 'ref');
  });

  test(
    'a picked folder the system won’t let it write to opens read-only: nothing lands in it',
    testOn: '!windows',
    () async {
      final root = await tempFolder('Obsidian', {'Note.md': '# Note', 'Sub/Deep.md': '[[Note]]'});
      await Process.run('chmod', ['555', root]);
      addTearDown(() => Process.run('chmod', ['755', root]));
      final before = await filesUnder(root);
      folders.nextPick = root;
      final record = (await host.pickFolder())!;
      expect(record.kind, VaultKind.folder);
      expect(record.name, 'Obsidian');
      expect(record.path, root);
      expect(record.isReadOnly, isTrue);
      final session = await openAndScan(record);
      expect(session.readOnly, isTrue);
      expect(session.config, const VaultConfig());
      expect((await session.index.allIndexedPaths()).toSet(), {
        VaultPath('Note.md'),
        VaultPath('Sub/Deep.md'),
      });
      await expectLater(session.vault.writeText(VaultPath('New.md'), 'x'), throwsA(isA<VaultAccessDenied>()));
      await session.close();
      expect(folders.released, [root]);
      expect(await filesUnder(root), before);
    },
  );

  test('a picked folder keeps the config it has; a stale bookmark comes back refreshed', () async {
    final root = await tempFolder('Shared', {
      '.noteduo/vault.json': '{"formatVersion": 1, "newNoteFolder": "Inbox"}',
    });
    folders
      ..nextPick = root
      ..stale = true;
    final session = await openAndScan((await host.pickFolder())!);
    expect(session.config.newNoteFolder, 'Inbox');
    expect(session.record.bookmark, 'bm2:$root');
  });

  test('the writing guide is in a new vault, on the disk only, and stays away once it is off', () async {
    final record = await host.createBuiltIn('Notes');
    final guide = File('${dirs.documents}/Notes/${WritingGuide.path.value}');
    var session = await openAndScan(record);
    expect(await guide.readAsBytes(), WritingGuide.bytes);
    expect(await session.vault.allItems(), isEmpty);
    expect(await session.index.allIndexedPaths(), isEmpty);
    await session.close();

    await guide.delete();
    session = await openAndScan(record);
    expect(await guide.exists(), isTrue, reason: 'an opened vault gets it back');
    await session.vault.writeMetadata('vault', session.config.withWritingGuide(on: false).toJson());
    await session.close();

    session = await openAndScan(record);
    expect(session.config.writingGuide, isFalse);
    expect(await guide.exists(), isFalse);
  });

  test('instructions somebody wrote in their vault stay as they are, the guide beside them', () async {
    const mine = {
      'My rules.md': 'My rules.',
      'README.md': 'My vault.',
      '.agents/skills/mine/SKILL.md': 'My own guide.',
      '.agents/notes.txt': 'x',
    };
    final root = await tempFolder('Mine', mine);
    folders.nextPick = root;
    final record = (await host.pickFolder())!;
    for (final on in [true, false]) {
      final session = await openAndScan(record);
      expect(await File('$root/${WritingGuide.path.value}').exists(), isTrue);
      await session.vault.writeMetadata('vault', session.config.withWritingGuide(on: !on).toJson());
      await session.vault.settleWritingGuide(on: !on);
      for (final MapEntry(key: path, value: text) in mine.entries) {
        expect(await File('$root/$path').readAsString(), text);
      }
      await session.close();
      if (on) await session.vault.fs.write('.noteduo/vault.json', utf8.encode('{"formatVersion": 1}'));
    }
  });

  test('a vault opens when the writing guide can’t be written', testOn: '!windows', () async {
    final record = await host.createBuiltIn('Notes');
    final folder = Directory('${dirs.documents}/Notes/.agents');
    await folder.create();
    await Process.run('chmod', ['555', folder.path]);
    addTearDown(() => Process.run('chmod', ['755', folder.path]));
    final session = await openAndScan(record);
    await session.vault.writeText(VaultPath('New.md'), 'x');
    expect(await folder.list().isEmpty, isTrue);
  });

  test('a vault whose folder is gone does not open, and nothing is left open', () async {
    final record = await host.createBuiltIn('Gone');
    await Directory('${dirs.documents}/Gone').delete();
    await expectLater(host.open(record), throwsA(isA<VaultUnavailable>()));

    final root = await tempFolder('Moved', {'a.md': 'a'});
    folders.nextPick = root;
    final picked = (await host.pickFolder())!;
    folders.unreachable.add(root);
    await expectLater(host.open(picked), throwsA(isA<Exception>()));
    folders.unreachable.clear();
    await Directory(root).delete(recursive: true);
    await expectLater(host.open(picked), throwsA(isA<VaultUnavailable>()));
    expect(folders.released, [root]);
    expect(await Directory('${dirs.caches}/indexes').list().isEmpty, isTrue);
  });

  test('forget deletes only the index cache; stale caches go, listed ones stay', () async {
    final a = await host.createBuiltIn('A');
    final b = await host.createBuiltIn('B');
    for (final r in [a, b]) {
      await (await openAndScan(r)).close();
    }
    await host.forget(a);
    expect(await File(dirs.indexPath(a.id)).exists(), isFalse);
    expect(await Directory('${dirs.documents}/A').exists(), isTrue);
    await File(dirs.indexPath('old')).writeAsString('');
    await host.removeStaleCaches([b.id]);
    expect(await File(dirs.indexPath('old')).exists(), isFalse);
    expect(await File(dirs.indexPath(b.id)).exists(), isTrue);
  });
}

final _bundled = {'Start here.md': Uint8List.fromList(utf8.encode('Since {{-3}}'))};
