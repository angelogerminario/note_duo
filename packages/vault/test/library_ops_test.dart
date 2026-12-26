import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  group('cleanFileName', () {
    test('forbidden characters become single spaces, trimmed', () {
      expect(cleanFileName('  a/b: c?  '), 'a b c');
      expect(cleanFileName('[[x]] #y ^z'), 'x y z');
      expect(cleanFileName('photo.png', keepExtension: true), 'photo.png');
    });

    test('dots at the ends go unless the extension is kept', () {
      expect(cleanFileName('..Notes..'), 'Notes');
      expect(cleanFileName('. a .'), 'a');
      expect(cleanFileName('v1.2'), 'v1.2');
      expect(cleanFileName('photo .png', keepExtension: true), 'photo.png');
    });

    test('control characters and newlines are spaces', () {
      expect(cleanFileName('a\tb\nc\u0007d'), 'a b c d');
    });

    test('empty when nothing is left', () {
      expect(cleanFileName(' [[ ]] '), '');
      expect(cleanFileName('...'), '');
    });

    test('long names are cut without splitting a surrogate pair', () {
      expect(cleanFileName('a' * 300).length, cleanFileNameLimit);
      final emoji = '${'a' * 199}😀b';
      final cut = cleanFileName(emoji);
      expect(cut, 'a' * 199);
      expect(fileNameProblem(cut), isNull);
    });

    test('every cleaned name is a valid one', () {
      for (final raw in ['x:y', ' #tag ', 'a|b|c', 'Ψ/Ω', 'note.', 'a\u0000b']) {
        final clean = cleanFileName(raw);
        expect(fileNameProblem(clean), isNull, reason: raw);
      }
    });
  });

  group('importFiles', () {
    late MemoryTestVault t;
    setUp(() => t = MemoryTestVault());
    tearDown(() => t.dispose());

    // Numbered names on collision, a dropped folder renamed once.
    test('numbers names that are taken, keeps dropped folders', () async {
      final v = t.vault;
      await v.create(t.p('Docs/photo.png'), bytes('old'));
      await v.createFolder(t.p('Docs/Trip'));
      final created = await v.importFiles([
        (relativePath: 'photo.png', bytes: bytes('new')),
        (relativePath: 'Trip/a.md', bytes: bytes('# A')),
        (relativePath: 'Trip/sub/b:c.pdf', bytes: bytes('pdf')),
      ], t.p('Docs'));
      expect(created.map((p) => p.value), ['Docs/photo 1.png', 'Docs/Trip 1/a.md', 'Docs/Trip 1/sub/b c.pdf']);
      expect(await v.readText(t.p('Docs/photo.png')), 'old');
      expect(await v.readText(t.p('Docs/photo 1.png')), 'new');
      expect((await v.item(t.p('Docs/Trip 1/sub'))).isFolder, isTrue);
    });

    test('into the root, hidden files skipped', () async {
      final v = t.vault;
      final created = await v.importFiles([
        (relativePath: '.DS_Store', bytes: bytes('junk')),
        (relativePath: 'Trip/.git/config', bytes: bytes('junk')),
        (relativePath: 'Trip/b.md', bytes: bytes('b')),
        (relativePath: r'Trip\c.md', bytes: bytes('c')),
      ], VaultPath.root);
      expect(created.map((p) => p.value), ['Trip/b.md', 'Trip/c.md']);
      expect(await v.exists(t.p('.DS_Store')), isFalse);
      expect(await v.exists(t.p('Trip/.git')), isFalse);
    });
  });

  group('BookmarkList', () {
    final a = VaultPath('a.md'), f = VaultPath('Folder'), inner = VaultPath('Folder/n.md');
    const empty = BookmarkList();

    test('toggle pins at the end and unpins', () {
      final one = empty.toggled(a, id: '1').toggled(f, id: '2');
      expect(one.items.map((b) => b.id), ['1', '2']);
      expect(one.isPinned(a), isTrue);
      final two = one.toggled(a, id: '3');
      expect(two.items.map((b) => b.id), ['2']);
      expect(two.isPinned(a), isFalse);
    });

    test('an anchor pin is not the file pin', () {
      final list = BookmarkList([Bookmark('1', a, anchor: 'Heading')]);
      expect(list.isPinned(a), isFalse);
      expect(list.toggled(a, id: '2').items.length, 2);
    });

    test('reorder, remove', () {
      final list = empty.toggled(a, id: '1').toggled(f, id: '2').toggled(inner, id: '3');
      expect(list.reordered(0, 2).items.map((b) => b.id), ['2', '3', '1']);
      expect(list.reordered(2, 0).items.map((b) => b.id), ['3', '1', '2']);
      expect(list.without('2').items.map((b) => b.id), ['1', '3']);
    });

    test('follows renames and folder moves', () {
      final list = BookmarkList([Bookmark('1', f), Bookmark('2', inner, anchor: 'H'), Bookmark('3', a)]);
      final moved = list.following(f, VaultPath('Archive/Old'))!;
      expect(moved.items.map((b) => b.path.value), ['Archive/Old', 'Archive/Old/n.md', 'a.md']);
      expect(moved.items[1].anchor, 'H');
      expect(list.following(VaultPath('b.md'), VaultPath('c.md')), isNull);
      // `Folder 2` is not inside `Folder`.
      expect(BookmarkList([Bookmark('1', VaultPath('Folder 2/x.md'))]).following(f, VaultPath('G')), isNull);
    });

    test('drops pins to trashed items', () {
      final list = BookmarkList([Bookmark('1', f), Bookmark('2', inner), Bookmark('3', a)]);
      expect(list.dropping(f)!.items.map((b) => b.id), ['3']);
      expect(list.dropping(VaultPath('x.md')), isNull);
    });

    test('round trip', () {
      final list = BookmarkList([Bookmark('1', inner, anchor: 'H', title: 'T')]);
      final back = BookmarkList.fromJson(jsonDecode(prettyJson(list.toJson())) as Map<String, Object?>);
      expect(back.items.single.path, inner);
      expect(back.items.single.anchor, 'H');
      expect(back.items.single.title, 'T');
    });
  });
}
