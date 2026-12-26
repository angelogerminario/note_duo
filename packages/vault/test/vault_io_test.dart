import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

// Reading, writing, moving and trashing, on every file system.

void main() {
  onEachFileSystem((make) {
    group('I/O', () {
      test('write and read back', () async {
        final t = make();
        await t.vault.writeText(t.p('Notes/Hello.md'), '# Hello\nWorld ✨');
        expect(await t.vault.readText(t.p('Notes/Hello.md')), '# Hello\nWorld ✨');
        expect(await t.vault.exists(t.p('Notes')), isTrue);
        expect(await t.vault.exists(t.p('Notes/Hello.md')), isTrue);
        expect(await t.vault.exists(t.p('Nope.md')), isFalse);
      });

      test('overwriting keeps the creation date (where the file system has one)', () async {
        final t = make();
        final path = t.p('A.md');
        await t.vault.writeText(path, 'one');
        final first = await t.vault.item(path);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await t.vault.writeText(path, 'two');
        final item = await t.vault.item(path);
        expect(await t.vault.readText(path), 'two');
        expect(item.size, 3);
        expect(item.modified.isAfter(first.modified), isTrue);
        if (t.hasCreationDates) {
          expect(item.created, first.created);
        } else {
          expect(item.created, isNull);
        }
      });

      test('reading a missing file: not found', () async {
        final t = make();
        await expectLater(t.vault.readText(t.p('x.md')), throwsVault(VaultNotFound(t.p('x.md'))));
        await expectLater(t.vault.item(t.p('x.md')), throwsVault(VaultNotFound(t.p('x.md'))));
      });

      test('create fails if something is there', () async {
        final t = make();
        await t.vault.create(t.p('A.md'), utf8.encode('a'));
        await expectLater(
          t.vault.create(t.p('A.md'), utf8.encode('b')),
          throwsVault(VaultAlreadyExists(t.p('A.md'))),
        );
        expect(await t.vault.readText(t.p('A.md')), 'a');
      });

      test('text decoding: BOM dropped, CRLF kept, UTF-16, Windows-1252', () async {
        final t = make();
        await t.externalWriteBytes('Win.md', [0xEF, 0xBB, 0xBF, ...utf8.encode('line1\r\nline2\r\n')]);
        expect(await t.vault.readText(t.p('Win.md')), 'line1\r\nline2\r\n');
        await t.externalWriteBytes('Latin.md', [0x63, 0x61, 0x66, 0xE9, 0x20, 0x80]);
        expect(await t.vault.readText(t.p('Latin.md')), 'café €');
        await t.externalWriteBytes('U16.md', [0xFF, 0xFE, 0x68, 0x00, 0xE9, 0x00]);
        expect(await t.vault.readText(t.p('U16.md')), 'hé');
        await t.externalWriteBytes('U16BE.md', [0xFE, 0xFF, 0x00, 0x68, 0xD8, 0x3D, 0xDE, 0x00]);
        expect(await t.vault.readText(t.p('U16BE.md')), 'h😀');
      });

      test('listing leaves hidden items out and sorts', () async {
        final t = make();
        await t.vault.writeText(t.p('b.md'), '');
        await t.vault.writeText(t.p('A.md'), '');
        await t.vault.writeText(t.p('Folder/Inner/c.md'), '');
        await t.vault.writeText(t.p('Folder/pic.png'), '');
        await t.externalWrite('.obsidian/app.json', '{}');
        await t.externalWrite('.trash/old.md', 'x');
        await t.externalWrite('Folder/.hidden.md', 'x');

        final all = await t.vault.allItems();
        expect(all.map((i) => i.path.value), [
          'A.md',
          'b.md',
          'Folder',
          'Folder/Inner',
          'Folder/Inner/c.md',
          'Folder/pic.png',
        ]);
        final top = await t.vault.items(VaultPath.root);
        expect(top.map((i) => i.path.value), ['A.md', 'b.md', 'Folder']);
        expect(top.firstWhere((i) => i.path.value == 'Folder').kind, VaultItemKind.folder);
        expect(top.firstWhere((i) => i.path.value == 'A.md').kind, VaultItemKind.note);
        final inner = await t.vault.items(t.p('Folder'));
        expect(inner.map((i) => i.path.value), ['Folder/Inner', 'Folder/pic.png']);
        expect(inner.last.kind, VaultItemKind.image);
      });

      test('items in a missing folder: not found', () async {
        final t = make();
        await expectLater(t.vault.items(t.p('Nope')), throwsVault(VaultNotFound(t.p('Nope'))));
      });

      test('unique paths', () async {
        final t = make();
        expect(await t.vault.uniquePath(t.p('Untitled.md')), t.p('Untitled.md'));
        await t.vault.writeText(t.p('Untitled.md'), '');
        expect(await t.vault.uniquePath(t.p('Untitled.md')), t.p('Untitled 1.md'));
        await t.vault.writeText(t.p('Untitled 1.md'), '');
        expect(await t.vault.uniquePath(t.p('Untitled.md')), t.p('Untitled 2.md'));
        // Numbered names go on with their numbers.
        expect(await t.vault.uniquePath(t.p('Untitled 1.md')), t.p('Untitled 2.md'));
        await t.vault.createFolder(t.p('Projects'));
        expect(await t.vault.uniquePath(t.p('Projects')), t.p('Projects 1'));
        await t.vault.writeText(t.p('Sub/Note.md'), '');
        expect(await t.vault.uniquePath(t.p('Sub/Note.md')), t.p('Sub/Note 1.md'));
        await t.vault.writeText(t.p('Up.MD'), '');
        expect((await t.vault.uniquePath(t.p('Up.MD'))).value, 'Up 1.MD');
      });

      test('createFolder is idempotent but refuses a file', () async {
        final t = make();
        await t.vault.createFolder(t.p('A/B'));
        await t.vault.createFolder(t.p('A/B'));
        expect((await t.vault.item(t.p('A/B'))).kind, VaultItemKind.folder);
        await t.vault.writeText(t.p('F.md'), '');
        await expectLater(t.vault.createFolder(t.p('F.md')), throwsVault(VaultAlreadyExists(t.p('F.md'))));
      });

      test('invalid names are refused for new items only', () async {
        final t = make();
        for (final name in [
          'a#b.md',
          'x|y.md',
          '[x].md',
          'a^b.md',
          'a:b.md',
          ' lead.md',
          'trail .md',
          'dot.',
          '.hidden.md',
        ]) {
          await expectLater(t.vault.writeText(t.p(name), ''), throwsVault(VaultInvalidName(name)));
        }
        await expectLater(t.vault.createFolder(t.p('a#b')), throwsVault(const VaultInvalidName('a#b')));
        // An oddly named file another app wrote can still be updated.
        await t.externalWrite('odd#name.md', 'old');
        await t.vault.writeText(t.p('odd#name.md'), 'new');
        expect(await t.vault.readText(t.p('odd#name.md')), 'new');
      });

      test('writing over a folder fails', () async {
        final t = make();
        await t.vault.createFolder(t.p('Dir'));
        await expectLater(t.vault.writeText(t.p('Dir'), 'x'), throwsVault(VaultAlreadyExists(t.p('Dir'))));
      });

      test('a decomposed name on disk is found by its composed spelling', () async {
        final t = make();
        await t.externalWrite('Café.md', 'x');
        expect(await t.vault.readText(t.p('Café.md')), 'x');
        final listed = (await t.vault.allItems()).single.path;
        expect(listed, t.p('Café.md'));
      });
    });

    group('metadata', () {
      test('round trip, written exactly as an earlier version wrote it', () async {
        final t = make();
        expect(await t.vault.readMetadata('sample'), isNull);
        await t.vault.writeMetadata('sample', {
          'urls': ['a/b'],
          'name': 'x',
          'none': <String>[],
        });
        expect(await t.vault.readMetadata('sample'), {
          'name': 'x',
          'urls': ['a/b'],
          'none': <String>[],
        });
        expect(
          await t.rawRead('.noteduo/sample.json'),
          '{\n  "name" : "x",\n  "none" : [\n\n  ],\n  "urls" : [\n    "a/b"\n  ]\n}\n',
        );
        expect(await t.vault.allItems(), isEmpty, reason: 'hidden from listings');
      });

      test('a bad metadata name', () async {
        final t = make();
        await expectLater(
          t.vault.writeMetadata('../x', {'a': 1}),
          throwsVault(const VaultInvalidName('../x')),
        );
        await expectLater(t.vault.readMetadata('.x'), throwsVault(const VaultInvalidName('.x')));
      });

      test('files in a metadata folder (the vault’s fonts): kept, listed, hidden', () async {
        final t = make();
        expect(await t.vault.metadataFiles('fonts'), isEmpty);
        await t.vault.writeMetadataFile('fonts', 'Lora-700.ttf', Uint8List.fromList([1, 2, 3]));
        await t.vault.writeMetadataFile('fonts', 'Lora-400.ttf', Uint8List.fromList([4]));
        await t.externalWrite('.noteduo/fonts/.DS_Store', 'x');
        expect(await t.vault.metadataFiles('fonts'), ['Lora-400.ttf', 'Lora-700.ttf']);
        expect(await t.vault.readMetadataFile('fonts', 'Lora-700.ttf'), [1, 2, 3]);
        expect(await t.vault.allItems(), isEmpty, reason: 'hidden from listings');
        for (final (folder, name) in [('../x', 'a'), ('fonts', '../a'), ('.x', 'a'), ('fonts', '')]) {
          await expectLater(
            t.vault.writeMetadataFile(folder, name, Uint8List(0)),
            throwsA(isA<VaultInvalidName>()),
          );
        }
      });

      test('bootstrap writes the default config', () async {
        final t = make();
        if (t is IoTestVault) await t.dir.delete(recursive: true);
        final config = await t.vault.bootstrap();
        expect(config, const VaultConfig());
        expect(await t.fileExists('.noteduo/vault.json'), isTrue);
        expect(
          VaultConfig.fromJson((await t.vault.readMetadata('vault'))! as Map<String, Object?>),
          const VaultConfig(),
        );
      });

      test('bootstrap migrates a config without a version and keeps its values', () async {
        final t = make();
        await t.externalWrite('.noteduo/vault.json', '{"attachmentFolder": "files", "future": [1]}');
        final config = await t.vault.bootstrap();
        expect(config.formatVersion, VaultConfig.currentFormatVersion);
        expect(config.attachmentFolder, 'files');
        expect(config.dailyNoteFolder, const VaultConfig().dailyNoteFolder);
        final stored = (await t.vault.readMetadata('vault'))! as Map<String, Object?>;
        expect(stored['formatVersion'], VaultConfig.currentFormatVersion);
        expect(stored['future'], [1], reason: 'unknown keys survive');
      });

      test('bootstrap refuses a newer format', () async {
        final t = make();
        await t.externalWrite('.noteduo/vault.json', '{"formatVersion": 99}');
        await expectLater(t.vault.bootstrap(), throwsVault(const VaultNewerFormat(99)));
      });
    });

    group('move and trash', () {
      test('move a file, creating parents', () async {
        final t = make();
        await t.vault.writeText(t.p('A.md'), 'x');
        await t.vault.move(t.p('A.md'), t.p('New/Deep/B.md'));
        expect(await t.fileExists('A.md'), isFalse);
        expect(await t.vault.readText(t.p('New/Deep/B.md')), 'x');
      });

      test('move fails when the destination exists or the source is missing', () async {
        final t = make();
        await t.vault.writeText(t.p('A.md'), 'a');
        await t.vault.writeText(t.p('B.md'), 'b');
        await expectLater(
          t.vault.move(t.p('A.md'), t.p('B.md')),
          throwsVault(VaultAlreadyExists(t.p('B.md'))),
        );
        await expectLater(t.vault.move(t.p('Z.md'), t.p('Y.md')), throwsVault(VaultNotFound(t.p('Z.md'))));
      });

      test('case-only rename', () async {
        final t = make();
        await t.vault.writeText(t.p('note.md'), 'x');
        await t.vault.move(t.p('note.md'), t.p('Note.md'));
        expect(await t.rawNames(''), ['Note.md']);
        expect(await t.vault.readText(t.p('Note.md')), 'x');
      });

      test("a folder can't move into itself", () async {
        final t = make();
        await t.vault.createFolder(t.p('A'));
        await expectLater(t.vault.move(t.p('A'), t.p('A/B')), throwsA(isA<VaultIoError>()));
      });

      test('a move refuses an invalid new name but keeps an odd existing one', () async {
        final t = make();
        await t.vault.writeText(t.p('A.md'), '');
        await expectLater(
          t.vault.move(t.p('A.md'), t.p('A#.md')),
          throwsVault(const VaultInvalidName('A#.md')),
        );
        await t.externalWrite('odd#.md', '');
        await t.vault.move(t.p('odd#.md'), t.p('Sub/odd#.md'));
        expect(await t.fileExists('Sub/odd#.md'), isTrue);
      });

      test('trash uses unique names', () async {
        final t = make();
        await t.vault.writeText(t.p('Note.md'), '1');
        await t.vault.trash(t.p('Note.md'));
        await t.vault.writeText(t.p('Folder/Note.md'), '2');
        await t.vault.trash(t.p('Folder/Note.md'));
        expect(await t.fileExists('Note.md'), isFalse);
        expect(await t.rawRead('.trash/Note.md'), '1');
        expect(await t.rawRead('.trash/Note 1.md'), '2');
        expect((await t.vault.allItems()).map((i) => i.path.value), ['Folder']);
      });

      test('trash a folder', () async {
        final t = make();
        await t.vault.writeText(t.p('Dir/a.md'), '');
        await t.vault.trash(t.p('Dir'));
        expect(await t.fileExists('.trash/Dir/a.md'), isTrue);
        expect(await t.vault.allItems(), isEmpty);
      });
    });
  });

  test('a vault whose folder is gone lists nothing', () async {
    final vault = Vault(
      IoFileSystem('${Directory.systemTemp.path}/nonexistent-${DateTime.now().microsecondsSinceEpoch}'),
    );
    expect(await vault.allItems(), isEmpty);
    await vault.close();
  });

  test('bookmarks tolerate missing and bad items', () {
    expect(BookmarkList.fromJson(const {}).items, isEmpty);
    final list = BookmarkList.fromJson({
      'items': [
        {'id': '1', 'path': 'a.md', 'anchor': 'H'},
        {'id': 2},
        {'id': '3', 'path': '../x'},
      ],
    });
    expect(list.items.map((b) => (b.id, b.path.value, b.anchor)), [('1', 'a.md', 'H')]);
    expect(list.toJson(), {
      'items': [
        {'anchor': 'H', 'id': '1', 'path': 'a.md'},
      ],
    });
  });

  test('folders from Settings are made paths inside the vault; the rest is kept', () {
    const config = VaultConfig(dailyNoteFolder: 'Days', extra: {'future': 1});
    final changed = config.withFolders(
      newNoteFolder: ' Inbox/Today/ ',
      attachmentFolder: '../outside',
      drawingFolder: './ink//pens',
    );
    expect(changed.newNoteFolder, 'Inbox/Today');
    expect(changed.attachmentFolder, '', reason: 'outside the vault: the root');
    expect(changed.drawingFolder, 'ink/pens');
    expect(changed.dailyNoteFolder, 'Days');
    expect(changed.extra, {'future': 1});
    expect(config.withFolders(newNoteFolder: '   ').newNoteFolder, '');
    expect(config.withFolders(), config, reason: 'nothing given, nothing changed');
    expect(config.withFolders(attachmentFolder: ' ./Assets//img/ ').attachmentFolder, './Assets/img');
    expect(config.withFolders(attachmentFolder: '.').attachmentFolder, './');
    expect(config.withFolders(attachmentFolder: './../x').attachmentFolder, './');
  });

  test('attachments go next to the note by default; ./ is its folder; a plain path is from the root', () {
    final note = VaultPath('Projects/Duo/Plan.md');
    expect(const VaultConfig().attachmentFolderFor(note).value, 'Projects/Duo/attachments');
    expect(const VaultConfig().attachmentFolderFor(VaultPath('Top.md')).value, 'attachments');
    expect(const VaultConfig().attachmentFolderFor(null).value, 'attachments');
    expect(const VaultConfig(attachmentFolder: './').attachmentFolderFor(note).value, 'Projects/Duo');
    expect(const VaultConfig(attachmentFolder: 'Files/In').attachmentFolderFor(note).value, 'Files/In');
    expect(const VaultConfig(attachmentFolder: '').attachmentFolderFor(note).isRoot, isTrue);
  });

  test('the old default, one attachments folder at the root, reads as one next to each note', () {
    expect(VaultConfig.fromJson({'attachmentFolder': 'attachments'}).attachmentFolder, './attachments');
    expect(VaultConfig.fromJson({}).attachmentFolder, './attachments');
    expect(VaultConfig.fromJson({'attachmentFolder': 'Files'}).attachmentFolder, 'Files');
  });

  test('text encodes as UTF-8 without a BOM', () {
    expect(encodeText('é'), Uint8List.fromList([0xC3, 0xA9]));
  });
}
