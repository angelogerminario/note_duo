import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

List<BlockKind> kinds(String text) => [for (final b in splitBlocks(text)) b.kind];

const k = BlockKind.values;

void main() {
  group('codeLines: what code shows (CommonMark §4.4–4.5)', () {
    List<String> shown(String text) {
      final b = splitBlocks(text).firstWhere((b) => b.kind == BlockKind.code);
      return [for (final r in b.codeLines()) r.of(b.source)];
    }

    test('indented code loses 4 columns of indent, a tab counting to the next stop', () {
      expect(shown('    a\n      b\n\n\tc\n  \td\n'), ['a', '  b', '', 'c', 'd']);
    });

    test('a fence’s lines lose as much of its indent as they have, without the fences', () {
      expect(shown('  ```\n  a\n    b\nc\n  ```\n'), ['a', '  b', 'c']);
      expect(shown('```\n```\n'), isEmpty);
    });

    test('in a quote, the lines start after the markers', () {
      expect(shown('> ```\n> x\n>  y\n> ```\n'), ['x', ' y']);
    });
  });

  group('whole blocks inside quotes and callouts', () {
    test('a fence in a callout is one code block with its quote markers', () {
      final blocks = splitBlocks('> [!example]\n> ```js\n> let x = 1 // # not a heading\n> ```\n> after\n');
      expect(blocks.map((b) => b.kind), [
        BlockKind.calloutHeader,
        BlockKind.code,
        BlockKind.quote,
        BlockKind.blank,
      ]);
      final code = blocks[1];
      expect(code.quoteLevel, 1);
      expect(code.language, 'js');
      expect(code.calloutType, 'example');
      expect(code.innerText, '```js\nlet x = 1 // # not a heading\n```');
      expect(code.isFenced, isTrue);
      expect(blocks[2].calloutType, 'example', reason: 'the callout goes on after the fence');
    });

    test('the fence ends with the quote: a line without markers is outside', () {
      final blocks = splitBlocks('> ```\n> code\nplain\n> ```');
      expect(blocks.map((b) => b.kind), [
        BlockKind.code,
        BlockKind.quote,
        BlockKind.paragraph,
        BlockKind.code,
      ]);
      expect(blocks.first.closed, isFalse);
    });

    test('nested quote markers inside a level-1 fence are content', () {
      final code = splitBlocks('> ```\n> > x\n> ```').single;
      expect(code.kind, BlockKind.code);
      expect(code.innerText, '```\n> x\n```');
    });

    test('math and tables in quotes', () {
      expect(kinds('> \$\$\n> x^2\n> \$\$'), [BlockKind.math]);
      final blocks = splitBlocks('> [!info] T\n> | a | b |\n> | - | - |\n> | 1 | 2 |\n> text');
      expect(blocks.map((b) => b.kind), [BlockKind.calloutHeader, BlockKind.table, BlockKind.quote]);
      final table = parseTable(blocks[1])!;
      expect(table.columns, 2);
      expect(table.rows.single.cells.map((c) => c.of(blocks[1].source)), ['1', '2']);
    });

    test('CRLF inside a quoted fence', () {
      final code = splitBlocks('> ```\r\n> a\r\n> ```\r\n').first;
      expect(code.kind, BlockKind.code);
      expect(code.innerText, '```\na\n```');
      expect(code.lineEnding, '\r\n');
    });
  });

  group('indented code', () {
    test('after a blank line or at the top; runs over blank lines', () {
      final blocks = splitBlocks('    code\n    more\n\n    again\n\ntext');
      expect(blocks.map((b) => b.kind), [BlockKind.code, BlockKind.blank, BlockKind.paragraph]);
      expect(blocks.first.source, '    code\n    more\n\n    again\n');
      expect(blocks.first.isFenced, isFalse);
      expect(kinds('para\n\n\tcode'), [BlockKind.paragraph, BlockKind.blank, BlockKind.code]);
    });

    test('cannot interrupt a paragraph', () {
      expect(kinds('para\n    more'), [BlockKind.paragraph, BlockKind.paragraph]);
    });

    test('never inside a list: indented lines continue the item', () {
      expect(kinds('- a\n\n    b\n\n    c'), [
        BlockKind.bullet,
        BlockKind.blank,
        BlockKind.paragraph,
        BlockKind.blank,
        BlockKind.paragraph,
      ]);
      expect(kinds('- a\nlazy\n\n    b'), [
        BlockKind.bullet,
        BlockKind.paragraph,
        BlockKind.blank,
        BlockKind.paragraph,
      ]);
    });

    test('a list ends at a line at column 0 after a blank line', () {
      expect(kinds('- a\n\nb\n\n    code'), [
        BlockKind.bullet,
        BlockKind.blank,
        BlockKind.paragraph,
        BlockKind.blank,
        BlockKind.code,
      ]);
      expect(kinds('- a\n# H\n\n    code'), [
        BlockKind.bullet,
        BlockKind.heading,
        BlockKind.blank,
        BlockKind.code,
      ]);
    });

    test('after frontmatter and other whole blocks, headings and rules', () {
      expect(kinds('---\na: 1\n---\n    code'), [BlockKind.frontmatter, BlockKind.code]);
      expect(kinds('# H\n    code'), [BlockKind.heading, BlockKind.code]);
      expect(kinds('%%\nc\n%%\n    code'), [BlockKind.comment, BlockKind.code]);
      expect(kinds('> q\n    lazy'), [BlockKind.quote, BlockKind.paragraph]);
    });
  });

  group('HTML blocks', () {
    test('a block tag runs to the next blank line', () {
      final blocks = splitBlocks('<details>\n<summary>Hi</summary>\nBody\n</details>\n\nafter');
      expect(blocks.map((b) => b.kind), [BlockKind.html, BlockKind.blank, BlockKind.paragraph]);
      expect(blocks.first.source, '<details>\n<summary>Hi</summary>\nBody\n</details>\n');
    });

    test('comments and closing tags start one too; inline and unsafe tags do not', () {
      expect(kinds('<!-- note -->'), [BlockKind.html]);
      expect(kinds('</div>'), [BlockKind.html]);
      expect(kinds('<div class="x">'), [BlockKind.html]);
      expect(kinds('<script>alert(1)</script>'), [BlockKind.paragraph]);
      expect(kinds('<span>x</span>'), [BlockKind.paragraph]);
      expect(kinds('<divx>'), [BlockKind.paragraph]);
    });
  });

  group('footnote definitions', () {
    test('label and prefix; continuation lines are their own blocks', () {
      final blocks = splitBlocks('Text[^1]\n\n[^1]: The note\n    continued\n\nafter');
      expect(blocks.map((b) => b.kind), [
        BlockKind.paragraph,
        BlockKind.blank,
        BlockKind.footnote,
        BlockKind.paragraph,
        BlockKind.blank,
        BlockKind.paragraph,
      ]);
      final def = blocks[2];
      expect(def.label, '1');
      expect(def.prefix, '[^1]: ');
      expect(def.content, 'The note');
      expect(blocks[3].content, 'continued');
    });

    test('needs the colon and a label without spaces', () {
      expect(kinds('[^1] no colon'), [BlockKind.paragraph]);
      expect(kinds('[^a b]: x'), [BlockKind.paragraph]);
      expect(splitBlocks('[^note]:').single.label, 'note');
    });
  });

  group('tables', () {
    test('alignment, cells, escaped pipes', () {
      final block = splitBlocks('| a | b |\n| :-- | :-: |\n| **x** | y \\| z |\n\nafter').first;
      final t = parseTable(block)!;
      expect(t.alignments, [TableAlignment.left, TableAlignment.center]);
      expect(t.header.cells.map((c) => c.of(block.source)), ['a', 'b']);
      expect(t.rows.single.cells.map((c) => c.of(block.source)), ['**x**', r'y \| z']);
      expect(t.delimiter.of(block.source), '| :-- | :-: |');
      expect(t.header.pipes, hasLength(3));
    });

    test('without outer pipes; right alignment', () {
      final block = splitBlocks('a | b\n--|--:\n1 | 2').single;
      final t = parseTable(block)!;
      expect(t.alignments, [TableAlignment.none, TableAlignment.right]);
      expect(t.rows.single.cells.map((c) => c.of(block.source)), ['1', '2']);
    });

    test('the delimiter row must match the header column count', () {
      expect(kinds('a | b\nno delimiter'), [BlockKind.paragraph, BlockKind.paragraph]);
      expect(kinds('| a | b |\n| --- |'), [BlockKind.paragraph, BlockKind.paragraph]);
    });

    test('after a paragraph line; extra cells are cut', () {
      expect(kinds('Intro\n| a | b |\n| - | - |\n| 1 | 2 |'), [BlockKind.paragraph, BlockKind.table]);
      final block = splitBlocks('| a |\n| - |\n| 1 | 2 | 3 |').single;
      expect(parseTable(block)!.rows.single.cells, hasLength(1));
    });
  });

  test('thematic breaks', () {
    expect(kinds('***\n- - -\n___\n'), [BlockKind.rule, BlockKind.rule, BlockKind.rule, BlockKind.blank]);
  });

  test('task states; `[]` is not a task', () {
    final blocks = splitBlocks('- [ ] a\n- [x] b\n- [/] c\n- [-] d\n- [>] e\n- [?] f\n- [ ]\n- [] not');
    expect(blocks.map((b) => b.taskState), [' ', 'x', '/', '-', '>', '?', ' ', null]);
    expect(blocks.last.kind, BlockKind.bullet);
    expect(blocks.last.content, '[] not');
  });

  test('frontmatter: not after a blank line', () {
    expect(kinds('\n---\na: b\n---').first, BlockKind.blank);
  });

  test('every kind is reachable', () {
    final seen = <BlockKind>{
      for (final b in splitBlocks(
        [
          '---',
          'a: 1',
          '---',
          '# h',
          'p',
          '- b',
          '1. o',
          '- [ ] t',
          '> q',
          '> [!note]',
          '***',
          '```',
          'c',
          '```',
          r'$$x$$',
          '%% c %%',
          '| a |',
          '| - |',
          '<div>',
          '',
          '[^1]: f',
        ].join('\n'),
      ))
        b.kind,
    };
    expect(seen, containsAll(k.toSet()));
  });
}
