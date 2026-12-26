import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

// Which file a link leads to.

void main() {
  final index = makeIndex([
    Note('Note.md'),
    Note('Projects/Note.md'),
    Note('Projects/Duo App.md', aliases: ['Duo', 'The Phone']),
    Note('Archive/Old/Plan.md'),
    Note('Work/Plan.md'),
    Note('Deep/Nested/Folder/Unique.md'),
    Note('v1.2 release.md'),
    Note('Notes/My Note.md'),
    Note('Café/Crème.md'),
  ], files: ['attachments/photo.png', 'attachments/drawings/d-ABC.svg', 'Boards/Map.canvas', 'Note.pdf']);

  String? resolve(String target, [String? from]) =>
      index.resolve(target, from: from == null ? null : VaultPath(from))?.value;

  test('the exact path from the root wins', () {
    expect(resolve('Note'), 'Note.md');
    expect(resolve('Note', 'Projects/Duo App.md'), 'Note.md');
    expect(resolve('Projects/Note'), 'Projects/Note.md');
  });

  test('case-insensitive, extension optional', () {
    expect(resolve('projects/duo app'), 'Projects/Duo App.md');
    expect(resolve('Duo App.md'), 'Projects/Duo App.md');
    expect(resolve('DUO APP.MD'), 'Projects/Duo App.md');
  });

  test('the same folder beats the shortest path', () {
    expect(resolve('Plan', 'Archive/Old/Other.md'), 'Archive/Old/Plan.md');
    // From elsewhere the shortest path wins.
    expect(resolve('Plan', 'Note.md'), 'Work/Plan.md');
    expect(resolve('Plan'), 'Work/Plan.md');
  });

  test('partial folder paths match by suffix', () {
    expect(resolve('Old/Plan'), 'Archive/Old/Plan.md');
    expect(resolve('Folder/Unique'), 'Deep/Nested/Folder/Unique.md');
    expect(resolve('Wrong/Unique'), isNull);
  });

  test('aliases resolve as a fallback', () {
    expect(resolve('the phone'), 'Projects/Duo App.md');
    expect(resolve('Duo'), 'Projects/Duo App.md');
    // Not with a folder part.
    expect(resolve('Projects/The Phone'), isNull);
  });

  test('attachments resolve by their full name', () {
    expect(resolve('photo.png'), 'attachments/photo.png');
    expect(resolve('d-ABC.svg'), 'attachments/drawings/d-ABC.svg');
    expect(resolve('Map.canvas'), 'Boards/Map.canvas');
    expect(resolve('Note.pdf'), 'Note.pdf');
    expect(resolve('photo'), isNull);
  });

  test('dots in note names are not extensions', () {
    expect(resolve('v1.2 release'), 'v1.2 release.md');
  });

  test('a link within a note resolves to it', () {
    expect(resolve('', 'Projects/Note.md'), 'Projects/Note.md');
    expect(resolve(''), isNull);
  });

  test('Markdown-style paths decode and resolve relative', () {
    expect(resolve('Notes/My%20Note.md'), 'Notes/My Note.md');
    expect(resolve('../Note.md', 'Projects/Duo App.md'), 'Note.md');
    expect(resolve('./Note.md', 'Projects/Duo App.md'), 'Projects/Note.md');
    expect(resolve('/Projects/Note.md'), 'Projects/Note.md');
    expect(resolve('../../escape.md', 'Note.md'), isNull);
    // obsidian_md hands Markdown targets over without `.md`.
    expect(resolve('../Note', 'Projects/Duo App.md'), 'Note.md');
  });

  test('missing targets give null', () {
    expect(resolve('Nope'), isNull);
    expect(resolve('Projects/Nope'), isNull);
  });

  test('targets match whatever their Unicode normalization', () {
    expect(resolve('Café/Crème'), 'Café/Crème.md');
    expect(resolve('crème'), 'Café/Crème.md');
  });
}
