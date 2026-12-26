import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// Reference links (CommonMark §4.7, §6.3): definitions found in a note's blocks, `[text][label]`
// resolved against them.

LinkRefs refsOf(String text) => LinkRefs.of(splitBlocks(text));

/// The definition lines of [text], as written.
List<String> definitionLines(String text) {
  final blocks = splitBlocks(text);
  final refs = LinkRefs.of(blocks);
  return [
    for (final b in blocks)
      if (refs.defines(b)) b.content,
  ];
}

void main() {
  test('a definition: label, destination as written, title unescaped, the first of a label wins', () {
    final refs = refsOf('[Foo  Bar]: /u\\*rl "t \\"q\\""\n[foo bar]: /second\n[a]: <my url>\n');
    expect((refs['foo bar']!.url, refs['foo bar']!.title), (r'/u\*rl', 't "q"'));
    expect(refs['FOO   bar']!.url, r'/u\*rl', reason: 'case and spacing don’t matter');
    expect(refs['a']!.url, 'my url');
    expect(refs['ẞ'], isNull);
    expect(refsOf('[SS]: /x')['ẞ']!.url, '/x', reason: 'Unicode case folding');
  });

  test('which lines define: not a paragraph’s continuation, quotes too', () {
    expect(definitionLines('[a]: /a\n[b]: /b\n\ntext\n[c]: /c\n\n> [d]: /d\n'), [
      '[a]: /a',
      '[b]: /b',
      '[d]: /d',
    ]);
    for (final no in [
      '[a]:',
      '[a]: /a "title" more',
      '[a]: <b>(c)',
      '[]: /a',
      '[a]: /a)',
      '[a] : /a',
      '    [a]: /a',
    ]) {
      expect(definitionLines(no), isEmpty, reason: no);
    }
  });

  test('a definition over lines: its destination or title on the next, a label going on (internal 1146)', () {
    const text =
        '[a]:\n/url-a\n[b]: /url-b\n"Title\nB"\n[c]: /url-c\n"bad" title\n[x]: /x\n\n'
        '[\nd\n]: /d\n\n> [q]:\n> /q (T)\n';
    final blocks = splitBlocks(text);
    final refs = LinkRefs.of(blocks);
    expect(refs['a']!.url, '/url-a');
    expect((refs['b']!.url, refs['b']!.title), ('/url-b', 'Title\nB'));
    expect(
      (refs['c']!.url, refs['c']!.title),
      ('/url-c', null),
      reason: 'a title with more after it isn’t one',
    );
    expect(refs['x'], isNull, reason: 'after a line of text, a paragraph’s lines are text');
    expect(refs['d']!.url, '/d');
    expect((refs['q']!.url, refs['q']!.title), ('/q', 'T'));
    expect(definitionLines(text), [
      '[a]:', '/url-a', '[b]: /url-b', '"Title', 'B"', '[c]: /url-c', //
      '[', 'd', ']: /d', '[q]:', '/q (T)',
    ]);
    String? on(String line) {
      final b = blocks.firstWhere((b) => b.content == line);
      return refs.destinationOn(b)?.range.of(b.source);
    }

    expect(
      [
        for (final l in ['[a]:', '/url-a', '"Title', ']: /d', '/q (T)']) on(l),
      ],
      [null, '/url-a', null, '/d', '/q'],
    );
  });

  test('full, collapsed and shortcut references; images; an undefined full label is text', () {
    const defs = '\n\n[d]: /url "T"\n[e]: /e';
    InlineNode? only(String line, InlineKind kind) {
      final text = '$line$defs';
      final nodes = parseInline(text, 0, line.length, false, refsOf(text));
      return all(nodes, kind).firstOrNull;
    }

    for (final line in ['[x][d]', '[d][]', '[d]', '[D]']) {
      final l = only(line, InlineKind.link)!;
      expect((l.url, l.title, l.range.end), ('/url', 'T', line.length), reason: line);
    }
    expect(only('![alt][e]', InlineKind.image)!.url, '/e');
    expect(only('[x][nope]', InlineKind.link), isNull, reason: 'no shortcut [x] either');
    expect(only('[e](not a link)', InlineKind.link)!.range.end, 3, reason: 'the reference, then text');
    expect(only('[x][d]', InlineKind.link)!.name, 'd');
    expect(parseInline('[d]').single.kind, InlineKind.text, reason: 'no definitions: text');
  });

  test('a link’s text holds no link: the inner one wins, even nested deep', () {
    const s = '[a [b](u) c](v)';
    final nodes = parseInline(s);
    expect(all(nodes, InlineKind.link).map((l) => l.url), ['u']);
    expect(nodes.first.range.of(s), '[a ', reason: 'the outer bracket is text');
    expect(parseInline('![[a](u)](v)').single.kind, InlineKind.image, reason: 'an image may hold one');
    final deep = '${'[' * 60}x${'](u)' * 60}';
    final watch = Stopwatch()..start();
    expect(all(parseInline(deep), InlineKind.link), hasLength(1));
    expect(watch.elapsedMilliseconds, lessThan(500));
  });

  test('a ] inside an autolink or a tag closes no brackets', () {
    const s = '[a <https://x.io/?q=]> b](u)';
    expect(all(parseInline(s), InlineKind.link).single.url, 'u');
  });

  test('metadata: a reference link reads as its text; a definition into the vault is the link', () {
    const s = 'See [the plan][p] and [web].\n\n[p]: Projects/Plan%20B.md#Goals\n[web]: https://a.com\n';
    final m = extractMetadata(s);
    expect(m.plainText, 'See the plan and web.');
    final link = m.links.single;
    expect(link.target, const WikiTarget('Projects/Plan B', heading: 'Goals'));
    expect(link.targetRange.of(s), 'Projects/Plan%20B.md', reason: 'where a rename changes it');
    expect(link.range.of(s), '[p]: Projects/Plan%20B.md#Goals');
    const over = 'See [p].\n\n[p]:\n  Plan.md "The plan"\n';
    expect(extractMetadata(over).links.single.targetRange.of(over), 'Plan.md', reason: 'on the next line');
  });
}
