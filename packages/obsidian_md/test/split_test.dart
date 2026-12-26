import 'dart:io';
import 'dart:math';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

List<BlockKind> kinds(String text) => [for (final b in splitBlocks(text)) b.kind];

void expectRoundTrip(String text) =>
    expect(splitBlocks(text).map((b) => b.source).join(), text, reason: 'round trip');

void main() {
  group('round trip', () {
    for (final name in ['CRLF.md', 'DuoApp.md', 'EdgeCases.md', 'Ideas.md', 'Welcome.md']) {
      test(name, () => expectRoundTrip(fixture(name)));
    }

    test('odd inputs', () {
      for (final text in [
        '',
        '\n',
        '\n\n',
        'a',
        'a\n',
        'a\r\n',
        '\r\n\r\n',
        '```',
        '```\n',
        '---',
        '---\n',
        r'$$',
        '%%',
        '| a |',
        '| a |\n| - |',
        '> ',
        '>',
        '- ',
        '- [ ]',
        '\t\n',
        'a\rb\n',
        '```\na\n',
        '---\nx: 1\n',
        '\u{1F600}\n',
        'é́\n',
      ]) {
        expectRoundTrip(text);
      }
    });

    test('random edits keep the invariant', () {
      final random = Random(7);
      const pieces = [
        '\n',
        '\r\n',
        '- ',
        '# ',
        '> ',
        '```',
        '~~~',
        r'$$',
        '%%',
        '|',
        '---',
        '[ ] ',
        '[!note] ',
        'text',
        ' ',
        '\t',
        '1. ',
        '* ',
        '==',
        '**',
      ];
      var text = fixture('Welcome.md');
      for (var n = 0; n < 2000; n++) {
        final at = random.nextInt(text.length + 1);
        if (random.nextBool() && text.isNotEmpty) {
          final end = min(text.length, at + random.nextInt(8));
          text = text.replaceRange(at, end, '');
        } else {
          text = text.replaceRange(at, at, pieces[random.nextInt(pieces.length)]);
        }
        expectRoundTrip(text);
      }
    });
  });

  test('empty note and final newline give an empty last line', () {
    expect(splitBlocks(''), [const SourceBlock(kind: BlockKind.blank, source: '', contentEnd: 0)]);
    expect(kinds('a'), [BlockKind.paragraph]);
    expect(kinds('a\n'), [BlockKind.paragraph, BlockKind.blank]);
    expect(splitBlocks('a\n').last.source, '');
  });

  test('DuoApp.md', () {
    final blocks = splitBlocks(fixture('DuoApp.md'));
    expect(blocks.map((b) => b.kind), [
      BlockKind.frontmatter,
      BlockKind.heading,
      BlockKind.blank,
      BlockKind.heading,
      BlockKind.bullet,
      BlockKind.bullet,
      BlockKind.blank,
      BlockKind.heading,
      BlockKind.paragraph,
      BlockKind.blank,
      BlockKind.task,
      BlockKind.blank,
    ]);
    expect(blocks[0].source, startsWith('---\ntags:'));
    expect(blocks[0].lineEnding, '\n');
    expect(blocks[3].prefix, '## ');
    expect(blocks[3].content, 'Layouts');
    expect(blocks[3].headingLevel, 2);
    expect(blocks[10].prefix, '- [ ] ');
    expect(blocks[10].taskState, ' ');
    expect(blocks[10].content, startsWith('Ship v1'));
  });

  test('EdgeCases.md', () {
    final blocks = splitBlocks(fixture('EdgeCases.md'));
    expect(blocks.map((b) => b.kind), [
      BlockKind.heading,
      BlockKind.blank,
      BlockKind.code,
      BlockKind.blank,
      BlockKind.calloutHeader,
      BlockKind.bullet,
      BlockKind.bullet,
      BlockKind.task,
      BlockKind.quote,
      BlockKind.quote,
      BlockKind.blank,
      BlockKind.table,
      BlockKind.blank,
      BlockKind.paragraph,
      BlockKind.blank,
      BlockKind.paragraph,
      BlockKind.blank,
    ]);
    final code = blocks[2];
    expect(code.language, 'python');
    expect(code.source, startsWith('```python\n# not a heading'));
    expect(code.source, endsWith('```\n'));
    expect(code.content, endsWith('```'));
    final header = blocks[4];
    expect(header.calloutType, 'note');
    expect(header.prefix, '> ');
    expect(header.content, '[!note]- Nested content');
    expect(blocks[5].calloutType, 'note');
    expect(blocks[6].prefix, '>   - ');
    expect(blocks[6].indent, 2);
    expect(blocks[7].quoteLevel, 1);
    expect(blocks[8].content, '');
    expect(blocks[9].content, 'Final paragraph.');
    expect(blocks[9].calloutType, 'note');
    expect(blocks[11].source.split('\n').where((l) => l.isNotEmpty), hasLength(4));
  });

  test('CRLF.md keeps \\r\\n as the line ending', () {
    final blocks = splitBlocks(fixture('CRLF.md'));
    expect(blocks.map((b) => b.kind), [
      BlockKind.paragraph,
      BlockKind.paragraph,
      BlockKind.task,
      BlockKind.blank,
    ]);
    expect(blocks[1].content, 'Line **two**');
    expect(blocks[1].lineEnding, '\r\n');
    expect(blocks[2].taskState, 'x');
  });

  test('Welcome.md', () {
    final k = kinds(fixture('Welcome.md'));
    expect(k.first, BlockKind.frontmatter);
    expect(k.where((x) => x == BlockKind.calloutHeader), hasLength(2));
    expect(k.where((x) => x == BlockKind.task), hasLength(5));
    expect(k.where((x) => x == BlockKind.math), hasLength(1));
    expect(k.where((x) => x == BlockKind.code), hasLength(2));
    expect(k.where((x) => x == BlockKind.table), hasLength(1));
    expect(k.where((x) => x == BlockKind.comment), hasLength(1));
    final tasks = splitBlocks(fixture('Welcome.md')).where((b) => b.kind == BlockKind.task);
    expect(tasks.map((t) => t.taskState), [' ', '/', 'x', '-', '>']);
  });

  group('lines', () {
    test('headings need a space; at most 6 hashes', () {
      expect(kinds('# A'), [BlockKind.heading]);
      expect(kinds('#tag'), [BlockKind.paragraph]);
      expect(kinds('####### seven'), [BlockKind.paragraph]);
      expect(splitBlocks('###### six').single.headingLevel, 6);
    });

    test('rules win over list markers and are dividers under text', () {
      expect(kinds('---'), [BlockKind.rule]);
      expect(kinds('- - -'), [BlockKind.rule]);
      expect(kinds('***'), [BlockKind.rule]);
      expect(kinds('--'), [BlockKind.paragraph]);
      expect(kinds('text\n---'), [BlockKind.paragraph, BlockKind.rule]);
      expect(splitBlocks('---').single.content, '');
    });

    test('list items, ordered items and tasks', () {
      final blocks = splitBlocks('- a\n  * b\n\t+ c\n12. d\n3) e\n- [x] f\n- [ ]\n-x\n');
      expect(blocks.map((b) => b.kind), [
        BlockKind.bullet,
        BlockKind.bullet,
        BlockKind.bullet,
        BlockKind.ordered,
        BlockKind.ordered,
        BlockKind.task,
        BlockKind.task,
        BlockKind.paragraph,
        BlockKind.blank,
      ]);
      expect(blocks.map((b) => b.indent), [0, 2, 4, 0, 0, 0, 0, 0, 0]);
      expect(blocks[3].marker, '12.');
      expect(blocks[3].content, 'd');
      expect(blocks[6].content, '');
    });

    test('under a paragraph line, outside a list, an item needs text and an ordered one is 1.', () {
      const p = BlockKind.paragraph, o = BlockKind.ordered, u = BlockKind.bullet;
      expect(kinds('The number is\n14. The doors are 6.'), [p, p]);
      expect(kinds('foo\n*\nfoo\n1.'), [p, p, p, p]);
      expect(kinds('Steps:\n1. one\n2. two\nNote:\n- x'), [p, o, o, p, u]);
      expect(kinds('1. a\nlazy\n5. b\n\n-'), [
        o,
        p,
        o,
        BlockKind.blank,
        u,
      ], reason: 'in a list, after a blank line');
      expect(kinds('> q\n> 3. x\n> - y'), [BlockKind.quote, BlockKind.quote, u]);
    });

    test('a > line indented to an open item’s text is a quote inside it (outerIndent)', () {
      List<(BlockKind, int)> of(String s) => [for (final b in splitBlocks(s)) (b.kind, b.outerIndent)];
      const q = BlockKind.quote, u = BlockKind.bullet, o = BlockKind.ordered, p = BlockKind.paragraph;
      expect(of('- a\n  > b\n  > - c\n- d\n> e'), [(u, 0), (q, 2), (u, 2), (u, 0), (q, 0)]);
      expect(of('1.  A\n    > in the item, 4 in\n  > not: less than its text'), [(o, 0), (q, 4), (q, 0)]);
      expect(of('- a\n\n> b\n  > c'), [(u, 0), (BlockKind.blank, 0), (q, 0), (q, 0)]);
      expect(of('- a\n\tlazy, 4 in\n  > y'), [(u, 0), (p, 0), (q, 2)]);
      expect(of('- a\n        > code-deep'), [(u, 0), (p, 0)], reason: 'its > more than 3 past the text');
    });

    test('indented code: 4 columns past the text of the item it is in, after a blank line', () {
      String code(String s) => [
        for (final b in splitBlocks(s))
          if (b.kind == BlockKind.code)
            '${b.outerIndent}:${[for (final l in b.codeLines()) l.of(b.source)].join('|')}',
      ].join(' ');
      expect(code('- foo\n\n      bar\n\n\n      baz'), '2:bar|||baz');
      expect(code('  10.  foo\n\n           bar'), '7:bar');
      expect(code('- foo\n\n    not code: 4 < 2 + 4'), '');
      expect(code('- foo\n      no blank line: it goes on the item'), '');
      expect(
        code('1. a\n\n  2. b\n\n    3. c'),
        '0:3. c',
        reason: 'past no item’s text: code from the margin',
      );
      expect(code('- a\n\t- b\n\n\t\tc, 8 < 6 + 4'), '');
      expect(code('- a\n\n  ```\n  x\n  ```'), '2:x', reason: 'a fence in an item: drawn from its text');
    });

    test('itemColumn: indent, marker and 1–4 spaces after it; 1 when more or none', () {
      final cols = [
        for (final b in splitBlocks('- a\n  10.  b\n-     code\n-\n> 1.\tc\n- [ ] t')) b.itemColumn,
      ];
      expect(cols, [2, 7, 2, 2, 4, 2]);
    });

    test('quotes and callouts', () {
      final blocks = splitBlocks('> a\n> > b\n>> c\n> [!TIP]+ Title\n> body\n\n> after\n');
      expect(blocks.map((b) => b.quoteLevel), [1, 2, 2, 1, 1, 0, 1, 0]);
      expect(blocks[3].kind, BlockKind.calloutHeader);
      expect(blocks[3].calloutType, 'tip');
      expect(blocks[4].calloutType, 'tip');
      expect(blocks[6].calloutType, isNull, reason: 'a blank line ends the callout');
      expect(blocks[1].prefix, '> > ');
    });

    test('paragraph indent is prefix, content is the text', () {
      final b = splitBlocks('   indented').single;
      expect(b.kind, BlockKind.paragraph);
      expect(b.prefix, '   ');
      expect(b.content, 'indented');
    });
  });

  group('whole blocks', () {
    test('fences close with the same character and at least the same length', () {
      expect(kinds('````\n```\n````\nx'), [BlockKind.code, BlockKind.paragraph]);
      expect(kinds('```\n~~~\n```'), [BlockKind.code]);
      expect(splitBlocks('~~~ js extra\nx\n~~~').single.language, 'js');
    });

    test('an unclosed fence is one line, not the rest of the note', () {
      final blocks = splitBlocks('```\n# Heading\ntext\n');
      expect(blocks.map((b) => b.kind), [
        BlockKind.code,
        BlockKind.heading,
        BlockKind.paragraph,
        BlockKind.blank,
      ]);
      expect(blocks.first.closed, isFalse);
    });

    test('a backtick fence info string cannot contain backticks', () {
      expect(kinds('``` a`b\nx\n```'), [BlockKind.paragraph, BlockKind.paragraph, BlockKind.code]);
    });

    test('math', () {
      expect(kinds('\$\$\nx\n\$\$'), [BlockKind.math]);
      expect(kinds(r'$$x^2$$'), [BlockKind.math]);
      expect(kinds('\$\$\nx'), [BlockKind.paragraph, BlockKind.paragraph]);
    });

    test('comments', () {
      expect(kinds('%%\nhidden\n%%\nx'), [BlockKind.comment, BlockKind.paragraph]);
      expect(kinds('%% one line %%'), [BlockKind.comment]);
      expect(kinds('%% open'), [BlockKind.paragraph]);
    });

    test('tables need a delimiter row with a pipe', () {
      expect(kinds('| a | b |\n| - | :-: |\n| 1 | 2 |\n\nx'), [
        BlockKind.table,
        BlockKind.blank,
        BlockKind.paragraph,
      ]);
      expect(kinds('a | b\n---'), [BlockKind.paragraph, BlockKind.rule]);
      expect(kinds('| a |\nb'), [BlockKind.paragraph, BlockKind.paragraph]);
    });

    test('frontmatter only at the very top and only when closed', () {
      expect(kinds('---\na: 1\n---\nx'), [BlockKind.frontmatter, BlockKind.paragraph]);
      expect(kinds('---\na: 1\n...\n'), [BlockKind.frontmatter, BlockKind.blank]);
      expect(kinds('---\na: 1'), [BlockKind.rule, BlockKind.paragraph]);
      expect(kinds('x\n---\na: 1\n---'), [
        BlockKind.paragraph,
        BlockKind.rule,
        BlockKind.paragraph,
        BlockKind.rule,
      ]);
    });
  });

  test('splits a 3,000-line note quickly', () {
    final text = List.filled(60, fixture('Welcome.md')).join('\n');
    expect('\n'.allMatches(text).length, greaterThan(3000));
    final watch = Stopwatch()..start();
    for (var n = 0; n < 5; n++) {
      splitBlocks(text);
    }
    final perSplit = watch.elapsedMicroseconds / 5;
    // JIT, debug-ish numbers; the AOT target is < 5 ms for 2k lines.
    expect(perSplit, lessThan(50000));
  });
}
