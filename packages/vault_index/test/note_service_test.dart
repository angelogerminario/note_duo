import 'dart:convert';
import 'dart:typed_data';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

// File edits applied, and the note service's rename end to end: plan, move, edits written,
// index following.

final a = VaultPath('a.md');

FileEdit edit(int start, int length, String replacement, {String? expected}) => FileEdit(
    path: a, range: SourceRange(start, start + length), replacement: replacement, expectedText: expected);

final class Fixture {
  Fixture() : vault = Vault(MemoryFileSystem(caseInsensitive: true), pollInterval: const Duration(minutes: 1)) {
    indexer = VaultIndexer(vault, index);
    service = NoteService(vault, index, indexer: indexer);
  }

  final Vault vault;
  final IndexRunner index = InlineIndexRunner.inMemory();
  late final VaultIndexer indexer;
  late final NoteService service;

  Future<void> start(Map<String, String> files) async {
    for (final MapEntry(:key, :value) in files.entries) {
      await vault.fs.createFolder(VaultPath(key).parent!.value);
      await vault.fs.write(key, Uint8List.fromList(utf8.encode(value)));
    }
    await indexer.start();
  }

  Future<String> text(String path) => vault.readText(VaultPath(path));

  Future<void> dispose() async {
    await indexer.stop();
    await vault.close();
    await index.close();
  }
}

void main() {
  group('applyFileEdits', () {
    test('applies back to front', () {
      final (text, n) = applyFileEdits('See [[Old]] and [[Old#H]].', [edit(6, 3, 'New Name'), edit(18, 3, 'New Name')]);
      expect(n, 2);
      expect(text, 'See [[New Name]] and [[New Name#H]].');
    });

    test('skips stale edits', () {
      final (text, n) = applyFileEdits('See [[Old]] here.', [
        edit(6, 3, 'New', expected: 'Old'),
        edit(0, 3, 'XXX', expected: 'Nope'),
      ]);
      expect(n, 1);
      expect(text, 'See [[New]] here.');
    });

    test('skips edits out of range or overlapping', () {
      final (text, n) = applyFileEdits('[[Old]]', [edit(2, 3, 'New'), edit(4, 2, 'zz'), edit(40, 1, 'x')]);
      expect(n, 1);
      expect(text, '[[Old]]'.replaceRange(4, 6, 'zz'));
    });

    test('UTF-16 offsets', () {
      final (text, _) = applyFileEdits('😀 [[Old]]', [edit(5, 3, 'Ψ', expected: 'Old')]);
      expect(text, '😀 [[Ψ]]');
    });
  });

  group('NoteService', () {
    late Fixture f;
    setUp(() => f = Fixture());
    tearDown(() => f.dispose());

    test('renaming a note updates the links to it, keeping headings and aliases', () async {
      await f.start({
        'Old.md': '# Old',
        'a.md': 'See [[Old]] and [[Old#H|the heading]] and [x](Old.md).',
        'b.md': 'Nothing here.',
      });
      final n = await f.service.rename(VaultPath('Old.md'), VaultPath('New Name.md'));
      expect(n, 3);
      expect(await f.text('a.md'), 'See [[New Name]] and [[New Name#H|the heading]] and [x](New%20Name.md).');
      expect(await f.vault.exists(VaultPath('Old.md')), isFalse);
      await f.indexer.settled();
      final backlinks = await f.index.backlinks(VaultPath('New Name.md'));
      expect(backlinks.map((b) => b.source.value), ['a.md', 'a.md', 'a.md']);
      expect((await f.index.quickSwitcher('New Name')).first.path.value, 'New Name.md');
    });

    test('moving a folder updates links to and inside it', () async {
      await f.start({
        'Projects/Duo/Plan.md': 'See [[Projects/Duo/Spec]] and [spec](./Spec.md).',
        'Projects/Duo/Spec.md': 'spec',
        'Projects/Duo/pic.png': 'png',
        'Index.md': '[[Projects/Duo/Plan]] [[Spec]] ![[pic.png]] [img](Projects/Duo/pic.png)',
      });
      await f.service.rename(VaultPath('Projects/Duo'), VaultPath('Archive/Duo'));
      expect(await f.text('Index.md'), '[[Archive/Duo/Plan]] [[Spec]] ![[pic.png]] [img](Archive/Duo/pic.png)');
      expect(await f.text('Archive/Duo/Plan.md'), 'See [[Archive/Duo/Spec]] and [spec](./Spec.md).');
      await f.indexer.settled();
      final paths = [for (final p in await f.index.allIndexedPaths()) p.value]..sort();
      expect(paths, ['Archive/Duo/Plan.md', 'Archive/Duo/Spec.md', 'Archive/Duo/pic.png', 'Index.md']);
      expect((await f.index.backlinks(VaultPath('Archive/Duo/Spec.md'))).map((b) => b.source.value).toSet(),
          {'Archive/Duo/Plan.md', 'Index.md'});
    });

    test('a file changed behind the index is left alone', () async {
      await f.start({'Old.md': '', 'a.md': 'See [[Old]].'});
      // Another app shifts the link before the index sees it.
      await f.vault.fs.write('a.md', Uint8List.fromList(utf8.encode('XXX See [[Old]].')));
      expect(await f.service.rename(VaultPath('Old.md'), VaultPath('New.md')), 0);
      expect(await f.text('a.md'), 'XXX See [[Old]].');
    });

    test('a case-only rename', () async {
      await f.start({'note.md': '', 'a.md': '[[note]]'});
      await f.service.rename(VaultPath('note.md'), VaultPath('Note.md'));
      expect(await f.text('a.md'), '[[Note]]');
      expect([for (final i in await f.vault.allItems()) i.path.value], ['a.md', 'Note.md']);
    });

    test('a rename onto an existing name fails and changes nothing', () async {
      await f.start({'Old.md': '', 'New.md': '', 'a.md': '[[Old]]'});
      await expectLater(f.service.rename(VaultPath('Old.md'), VaultPath('New.md')), throwsA(isA<VaultAlreadyExists>()));
      expect(await f.text('a.md'), '[[Old]]');
    });

    test('new notes get clean, unique names', () async {
      await f.start({});
      final first = await f.service.createNote(VaultPath('Daily'), title: 'a/b: c', body: '# A\n');
      final second = await f.service.createNote(VaultPath('Daily'), title: 'a b c');
      expect([first.value, second.value], ['Daily/a b c.md', 'Daily/a b c 1.md']);
      expect(await f.text('Daily/a b c.md'), '# A\n');
      expect(() => f.service.createNote(VaultPath.root, title: ' [[ ]] '), throwsA(isA<VaultInvalidName>()));
      final folder = await f.service.createFolder(VaultPath.root, 'Daily');
      expect(folder.value, 'Daily 1');
    });

    test('duplicate keeps the extension as spelled', () async {
      await f.start({'Note.MD': 'x'});
      final one = await f.service.duplicate(VaultPath('Note.MD'));
      final two = await f.service.duplicate(VaultPath('Note.MD'));
      expect([one.value, two.value], ['Note copy.MD', 'Note copy 1.MD']);
      expect(await f.text('Note copy.MD'), 'x');
    });
  });
}
