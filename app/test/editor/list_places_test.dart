// Where a list's lines start: one gutter per list, as wide as its widest number, and every line of
// an item at the item's text.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/list_places.dart';
import 'package:obsidian_md/obsidian_md.dart';

import 'support.dart';

List<ListPlace> _places(String text) => listPlacesOf(splitBlocks(text));

double _left(WidgetTester t, String text) => t.getTopLeft(find.text(text, findRichText: true)).dx;

void main() {
  test('the places found again around an edit are those of the whole note', () {
    const pieces = [
      '- a', '* b', '  - c', '    more', '1. one', '10. ten', '   2. two', 'text', '', '', '# T', '> - q', //
      '```\n- x\n```', '- [ ] t', '[^1]: n', '  goes on', '---',
    ];
    for (var seed = 0; seed < 400; seed++) {
      final r = Random(seed);
      String some(int n) => [for (var i = 0; i < n; i++) '${pieces[r.nextInt(pieces.length)]}\n'].join();
      final doc = EditorDoc(some(20))..listPlaces;
      for (var i = 0; i < 20; i++) {
        final from = r.nextInt(doc.text.length + 1), to = min(from + r.nextInt(5), doc.text.length);
        doc.replace(from, to, r.nextBool() ? '' : some(r.nextInt(3)));
        expect(doc.listPlaces, _places(doc.text), reason: 'seed $seed, edit $i:\n${doc.text}');
      }
    }
  });

  test('a list’s numbers share the room of the widest; another list has its own', () {
    final p = _places('1. a\n2. b\n   1. c\n10. d\n\nText\n\n1. e\n');
    expect([p[0].digits, p[1].digits, p[3].digits], [2, 2, 2]);
    expect(
      p[2],
      const ListPlace(inside: [2], digits: 1),
      reason: 'nested: at its item’s text, a list of its own',
    );
    expect(p[7].digits, 1);
    expect(_places('1. a\n\n2. b\n\n100. c\n').first.digits, 3, reason: 'blank lines don’t end a list');
  });

  test('a line of an item starts at its text, whatever the spaces typed', () {
    final p = _places('- a\n  b\n - c\n   d\n- e\n     f\n');
    expect(
      [
        for (final i in [1, 3, 5]) p[i].inside,
      ],
      [
        [0],
        [0],
        [0],
      ],
    );
    expect(p[2], ListPlace.none, reason: 'a sibling, one space in');
    expect(_places('- a\n  - b\n    c\n  d\n').map((p) => p.inside.length), [0, 1, 2, 1, 0]);
    expect(_places('- a\nb\n')[1], ListPlace.none, reason: 'a line at the margin stays there');
    expect(_places('- a\n\nb\n\n  c\n')[4].extra, 2, reason: 'the list is over: as typed');
    expect(_places('1. a\n  - b\n')[1].extra, 2, reason: 'no child, too near its text: as typed');
  });

  test('a quote and code in an item start at its text; a list in a quote inside its bars', () {
    final p = _places('10. a\n    > q\n\n    ```\n    x\n    ```\n\n> - a\n>   b\n');
    expect(
      [p[1].outer, p[3].outer],
      [
        [2],
        [2],
      ],
    );
    expect(p[6], const ListPlace(inside: [0]));
  });

  const note = '1. one\n10. ten\n    more\n\n- item\n  - child\n    under\n\nEnd\n';
  editorTest('on the page every line of an item starts at one edge', note, (t, h) async {
    expect(_left(t, 'ten'), _left(t, 'one'));
    expect(_left(t, 'more'), _left(t, 'one'));
    expect(_left(t, 'under'), _left(t, 'child'));
    expect(_left(t, 'child'), greaterThan(_left(t, 'item')));
    expect(_left(t, 'item'), greaterThan(_left(t, 'End')));
    final number = t.getRect(find.text('10.'));
    expect(number.left, greaterThanOrEqualTo(_left(t, 'End')), reason: 'the number inside its gutter');
    expect(number.right, lessThan(_left(t, 'ten')));
    // The caret's line keeps its place.
    final before = _left(t, 'more');
    await caretAt(t, h.editor, note.indexOf('more') + 2);
    expect(_left(t, 'more'), before);
  });
}
