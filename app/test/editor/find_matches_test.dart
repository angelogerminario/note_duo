// Find in a note: what counts as a match, so Replace All never breaks a link.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/find_matches.dart';

/// [text] with each match of [query] in ‹›.
String _found(String text, String query, {bool source = false}) {
  final doc = EditorDoc(text)..gridTables = !source;
  final out = StringBuffer();
  var at = 0;
  for (final (start, end) in findInNote(doc, query)) {
    out.write('${text.substring(at, start)}‹${text.substring(start, end)}›');
    at = end;
  }
  return '$out${text.substring(at)}';
}

void main() {
  test('a link’s address is no match, its words are', () {
    expect(
      _found('An apple, [apple pie](https://apple.com/apple "apple") and apple.\n', 'apple'),
      'An ‹apple›, [‹apple› pie](https://apple.com/apple "apple") and ‹apple›.\n',
    );
    expect(_found('- **[apple](apple.md)**\n', 'apple'), '- **[‹apple›](apple.md)**\n');
    expect(_found('# See [apple](apple.md)\n', 'apple'), '# See [‹apple›](apple.md)\n');
    expect(_found('> [!tip] [apple](apple.md)\n', 'apple'), '> [!tip] [‹apple›](apple.md)\n');
  });

  test('a link to a note: its name only when it shows', () {
    expect(_found('[[Apple]] [[Apple|an apple]]\n', 'apple'), '[[‹Apple›]] [[Apple|an ‹apple›]]\n');
    expect(_found('[[Apple]] [[Apple|pie]]\n', '[[Apple]]'), '‹[[Apple]]› [[Apple|pie]]\n');
  });

  test('pictures, embeds and tags are left alone', () {
    const text = '![apple](apple.png) ![[apple.png]] a<kbd>k</kbd>\n';
    expect(_found(text, 'apple'), text);
    expect(_found(text, 'kbd'), text);
  });

  test('a reference’s label and its definition stay the same', () {
    const definition = '\n[apple]: https://x.org\n[b]: https://apple.com\n';
    expect(
      _found('A [ripe apple][apple], [apple][], [apple] and [apple pie].\n$definition', 'apple'),
      'A [ripe ‹apple›][apple], [apple][], [apple] and [‹apple› pie].\n$definition',
    );
    expect(_found('[apple][b]\n$definition', 'apple'), '[‹apple›][b]\n$definition');
  });

  test('in a table’s cells; code is plain text', () {
    expect(
      _found('| apple | [apple](apple.md) |\n| --- | --- |\n| [[Apple\\|x]] | apple |\n', 'apple'),
      '| ‹apple› | [‹apple›](apple.md) |\n| --- | --- |\n| [[Apple\\|x]] | ‹apple› |\n',
    );
    expect(_found('```\n[a](apple)\n```\n', 'apple'), '```\n[a](‹apple›)\n```\n');
  });

  test('source mode finds what is written; properties never', () {
    expect(
      _found('---\ntags: [apple]\n---\n[a](apple.md)\n', 'apple', source: true),
      '---\ntags: [apple]\n---\n[a](‹apple›.md)\n',
    );
  });
}
