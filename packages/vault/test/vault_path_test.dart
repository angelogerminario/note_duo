import 'package:test/test.dart';
import 'package:vault/vault.dart';

// Vault paths: normalizing, NFC identity, Finder ordering.

void main() {
  test('normalizes', () {
    expect(VaultPath.tryParse('/a//b/./c.md')?.value, 'a/b/c.md');
    expect(VaultPath.tryParse(r'a\b.md')?.value, 'a/b.md');
    expect(VaultPath.tryParse('../x'), isNull);
    expect(VaultPath.tryParse('a/\x00'), isNull);
    expect(VaultPath('a/b/Note.MD').extension, 'md');
    expect(VaultPath('a/b/Note.md').stem, 'Note');
    expect(VaultPath('a/b/Note.md').parent, VaultPath('a/b'));
    expect(VaultPath('Note.md').parent, VaultPath.root);
    expect(VaultPath.root.parent, isNull);
    expect(VaultPath('.noteduo/vault.json').isHidden, isTrue);
    expect(VaultPath('.gitignore').extension, '', reason: 'a leading dot is not an extension');
    expect(VaultPath('a/b').child('c/d.md'), VaultPath('a/b/c/d.md'));
    expect(VaultPath('a/Note.md').withExtension('canvas'), VaultPath('a/Note.canvas'));
    expect(VaultPath('a/b').isWithin(VaultPath('a')), isTrue);
    expect(VaultPath('ab').isWithin(VaultPath('a')), isFalse);
    expect(VaultPath('x').isWithin(VaultPath.root), isTrue);
    expect(VaultPath('a/pic.PNG').kind, VaultItemKind.image);
    expect(() => VaultPath('../x'), throwsArgumentError);
  });

  test('composed and decomposed spellings are one path; the spelling is kept', () {
    const composed = 'Café.md', decomposed = 'Café.md';
    final a = VaultPath(composed), b = VaultPath(decomposed);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect({a: 1}[b], 1);
    expect(b.value, decomposed);
    expect(b.composed.value, composed);
    expect(VaultPath('Notes/$decomposed').isWithin(VaultPath('Notes')), isTrue);
  });

  test('Finder order: case-insensitive, numbers by value', () {
    final paths = ['b.md', 'Note 10.md', 'A.md', 'Note 2.md', 'note 1.md', 'Folder/x.md', 'Folder']
        .map(VaultPath.new)
        .toList()
      ..sort();
    expect(paths.map((p) => p.value),
        ['A.md', 'b.md', 'Folder', 'Folder/x.md', 'note 1.md', 'Note 2.md', 'Note 10.md']);
  });

  group('file names', () {
    test('valid', () {
      for (final name in ['Note.md', 'My note (2).md', 'Ünïcødé ✨.md', '2026-11-08.md', 'a.b.c', 'Folder']) {
        expect(isValidFileName(name), isTrue, reason: name);
      }
    });

    test('invalid', () {
      for (final name in [
        '', '   ', '.', '..', '.hidden', ' lead', 'trail ', 'end.', 'a/b', r'a\b', 'a:b', 'a*b',
        'a?b', 'a"b', 'a<b', 'a>b', 'a|b', 'a[b', 'a]b', 'a#b', 'a^b', 'tab\tname', 'x' * 256,
        'trail .md', 'nl\nx',
      ]) {
        expect(isValidFileName(name), isFalse, reason: name);
      }
      expect(isValidFileName('é' * 128), isFalse, reason: '256 UTF-8 bytes');
      expect(isValidFileName('é' * 127), isTrue);
    });

    test('problems read well', () {
      expect(fileNameProblem('a#b'), "Name can't contain “#”.");
      expect(fileNameProblem('ok.md'), isNull);
    });
  });
}
