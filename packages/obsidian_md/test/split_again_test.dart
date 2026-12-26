import 'dart:math';

import 'package:obsidian_md/mock_vault.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

// Splitting only around an edit gives what splitting the whole note does, whatever the edit.

/// Lines that open, close, go on with or end every construct, and pieces of them.
const _pieces = [
  '# Title',
  '## T ##',
  'text',
  'more text',
  'a | b',
  '| a | b |',
  '| --- | --- |',
  '--- | ---',
  '| 1 | 2 |', //
  '---', '***', '...', '', '', '', ' ', '- a', '- ', '* b', '  - c', '    - d', '1. one', '2. two', '10) ten',
  '- [ ] task', '- [x] done', '  more', '    code', '        deep', '\tcode', '> quote', '> ', '>> deeper',
  '> - in a quote', '  > in an item', '    > far in', '> [!note] Hi', '> [!tip]- Folded', '> > [!info] In', //
  '```',
  '```dart',
  '~~~',
  '````',
  '> ```',
  '  ```',
  '- ```',
  r'$$',
  r'$$ x $$',
  r'> $$',
  r'x $$',
  r'  $$ y',
  '%%',
  '%% c %%', 'end %%', '<div>', '</div>', '<!-- c', '-->', '<b>', '[^1]: note', '[^1]', '[a]: /url', '![[E]]',
  '<details>',
  'key: value',
  '^id',
  r'\| x',
  '===',
  r'$$|a',
  '%%|b',
  r'|$$|',
  r'- $$',
  '- %% c',
  '\r',
  '\u00a0',
  '\u00a0- a',
];

String _note(Random r, String end) {
  final lines = [for (var i = r.nextInt(30); i >= 0; i--) _pieces[r.nextInt(_pieces.length)]];
  if (r.nextInt(3) == 0) lines.insertAll(0, ['---', 'a: 1', if (r.nextBool()) '---']);
  return lines.join(end) + (r.nextBool() ? end : '');
}

/// A random edit of [text]: some characters away, some in.
(int from, int removed, String inserted) _edit(Random r, String text, String end) {
  final from = r.nextInt(text.length + 1);
  final removed = switch (r.nextInt(6)) {
    0 => r.nextInt(text.length - from + 1),
    < 4 => min(r.nextInt(6), text.length - from),
    _ => 0,
  };
  final inserted = switch (r.nextInt(8)) {
    0 => '',
    1 => end,
    2 =>
      r'-`$%>| #~*'
          '\n\r'[r.nextInt(12)],
    3 => _note(r, end),
    4 => '$end${_pieces[r.nextInt(_pieces.length)]}$end',
    5 => 'x',
    _ => _pieces[r.nextInt(_pieces.length)],
  };
  return (from, removed, inserted);
}

void main() {
  test('60,000 random edits of odd notes split as the whole note does', () {
    for (var seed = 0; seed < 2000; seed++) {
      final r = Random(seed), end = seed % 4 == 0 ? '\r\n' : '\n';
      var text = _note(r, end);
      var blocks = splitBlocks(text);
      for (var i = 0; i < 30; i++) {
        final was = text;
        final (from, removed, inserted) = _edit(r, text, end);
        text = text.replaceRange(from, from + removed, inserted);
        blocks = resplitBlocks(text, blocks, from: from, removed: removed, inserted: inserted.length);
        final whole = splitBlocks(text);
        if (blocks.length != whole.length ||
            !Iterable<int>.generate(whole.length).every((k) => blocks[k] == whole[k])) {
          fail(
            'seed $seed, edit $i: at $from, $removed away, "$inserted" in, of:\n$was\n'
            'split again:\n${blocks.join('\n')}\nwhole:\n${whole.join('\n')}',
          );
        }
        expect(blocks.map((b) => b.source).join(), text);
        if (text.length > 1500) break;
      }
    }
  });

  test('edits of long mock notes: the same blocks, those away from the edit not made again', () {
    final text = [for (final m in mockVault(count: 120)) m.text].join('\n\n');
    final r = Random(7);
    var now = text, blocks = splitBlocks(text), kept = 0, all = 0;
    for (var i = 0; i < 400; i++) {
      final from = r.nextInt(now.length + 1);
      final removed = r.nextInt(3) == 0 ? min(r.nextInt(80), now.length - from) : 0;
      final inserted = r.nextBool() ? 'x' : _pieces[r.nextInt(_pieces.length)];
      now = now.replaceRange(from, from + removed, inserted);
      final before = Set.of(blocks.map(identityHashCode));
      blocks = resplitBlocks(now, blocks, from: from, removed: removed, inserted: inserted.length);
      expect(blocks, splitBlocks(now), reason: 'edit $i: at $from, $removed away, "$inserted" in');
      all += blocks.length;
      kept += blocks.where((b) => before.contains(identityHashCode(b))).length;
    }
    expect(kept / all, greaterThan(0.5));
  });

  test('footnotes numbered with the marks found before are those of the note read anew', () {
    for (var seed = 0; seed < 300; seed++) {
      final r = Random(seed);
      const pieces = [
        'See [^a].',
        'And ^[one].',
        '[^a]: A',
        '[^b]: B',
        '| [^b] | x |\n| --- | --- |\n',
        '[c]',
        '',
      ];
      var text = [for (var i = 0; i < 12; i++) '${pieces[r.nextInt(pieces.length)]}\n'].join();
      var blocks = splitBlocks(text);
      for (var i = 0; i < 20; i++) {
        final from = r.nextInt(text.length + 1), removed = min(r.nextInt(4), text.length - from);
        final inserted = r.nextBool() ? '' : '\n${[...pieces, '[c]: /url', '[^a]: /url'][r.nextInt(9)]}\n';
        text = text.replaceRange(from, from + removed, inserted);
        blocks = resplitBlocks(text, blocks, from: from, removed: removed, inserted: inserted.length);
        final anew = splitBlocks(text);
        final now = Footnotes.of(blocks, LinkRefs.of(blocks)), whole = Footnotes.of(anew, LinkRefs.of(anew));
        for (var k = 0; k < blocks.length; k++) {
          expect(
            now.readsAs(blocks[k], whole, anew[k]),
            isTrue,
            reason: 'seed $seed, edit $i, block $k:\n$text',
          );
        }
      }
    }
  });
}
