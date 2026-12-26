import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// Inline parsing works on one line (or one table cell): the editor's blocks are lines, so
// emphasis doesn't span lines and there are no soft/hard break nodes.

List<String> contents(String s, List<InlineNode> nodes, InlineKind kind) => [
  for (final n in all(nodes, kind)) str(s, n.content),
];

List<String?> names(List<InlineNode> nodes, InlineKind kind) => [for (final n in all(nodes, kind)) n.name];

void main() {
  test('unescapeMarkdown drops a backslash before ASCII punctuation only', () {
    expect(unescapeMarkdown(r'\*a\* \\ \q \é'), r'*a* \ \q \é');
    expect(unescapeMarkdown('plain'), 'plain');
  });

  test('entityAt: named (the HTML list), decimal and hex references, always with their ;', () {
    String? at(String s) => entityAt(s, 0, s.length)?.$1;
    expect(
      [
        for (final s in ['&amp;', '&copy;', '&ngE;', '&#35;', '&#X22;', '&#x1F600;']) at(s),
      ],
      ['&', '©', '≧̸', '#', '"', '😀'],
    );
    expect([
      for (final s in ['&#0;', '&#xD800;', '&#1234567;']) at(s),
    ], List.filled(3, '\u{FFFD}'));
    for (final no in ['&copy', '&nosuch;', '&#;', '&#x;', '&#12345678;', '&#xabcdef0;', '& amp;', '&']) {
      expect(at(no), isNull, reason: no);
    }
    expect(entityAt('a&amp;b', 1, 7), ('&', 6));
  });

  test('an entity is a node standing for its character; it opens no syntax, not in code', () {
    const s = r'&copy; &#42;a&#42; `&amp;` \&amp; \\&amp;'; // escaped: text; after `\\`: an entity
    final nodes = inl(s);
    expect([for (final n in all(nodes, InlineKind.entity)) n.name], ['©', '*', '*', '&']);
    expect(all(nodes, InlineKind.emphasis), isEmpty);
    expect(extractMetadata('Caf&eacute; &amp; `&amp;`').plainText, 'Café & &amp;');
    expect(unescapeMarkdown(r'/f&ouml;&ouml; \&amp; &nosuch;'), r'/föö &amp; &nosuch;');
    final link = inl('[a](/f&ouml;o "&quot;q&quot;")').single;
    expect((link.url, link.title), ('/f&ouml;o', '"q"'), reason: 'its URL as written, its title read');
    expect(splitBlocks('```f&#246;o\nx\n```\n').first.language, 'föo');
  });

  test('an escape is text with its backslash a marker; a link’s title and a fence’s language '
      'resolve escapes, its URL keeps them', () {
    const e = r'a \* b';
    final esc = inl(e)[1];
    expect((esc.kind, str(e, esc.content)), (InlineKind.text, '*'));
    expect(markerTexts(e, esc), [r'\']);
    const s = r'[a](/u\*v "t\"q")';
    final link = inl(s).single;
    expect((link.url, link.title), (r'/u\*v', 't"q'));
    expect(splitBlocks('```c\\+\\+\nx\n```\n').first.language, 'c++');
  });

  test('emphasis, strong, strike, highlight with exact markers', () {
    const s = '*a* **b** ***c*** _d_ snake_case_word ~~s~~ ==h== **unclosed';
    final n = inl(s);
    final em = all(n, InlineKind.emphasis), strong = all(n, InlineKind.strong);
    expect(em.map((e) => str(s, e.content)), ['a', '**c**', 'd']);
    expect(strong.map((e) => str(s, e.content)), ['b', 'c']);
    expect(markerTexts(s, strong[0]), ['**', '**']);
    expect(markerTexts(s, em[0]), ['*', '*']);
    expect(em[1].children.map((c) => c.kind), [InlineKind.strong], reason: '***c*** = em(strong)');
    expect(contents(s, n, InlineKind.strikethrough), ['s']);
    expect(contents(s, n, InlineKind.highlight), ['h']);
    expect(markerTexts(s, all(n, InlineKind.highlight).single), ['==', '==']);
    expect(all(n, InlineKind.text).map((t) => str(s, t.range)).join(), contains('snake_case_word'));
    checkInvariants(s, n, 0, s.length);
  });

  test('intraword underscores and single tildes are literal', () {
    expect(all(inl('snake_case_word'), InlineKind.emphasis), isEmpty);
    expect(all(inl('~one~ ==='), InlineKind.strikethrough), isEmpty);
    expect(all(inl('a == b'), InlineKind.highlight), isEmpty);
    expect(all(inl('2 * 3 * 4'), InlineKind.emphasis), isEmpty);
    expect(all(inl('in*word*emph'), InlineKind.emphasis), hasLength(1));
  });

  test('nested emphasis and highlight', () {
    final strong = all(inl('**bold *and italic* ==mark==**'), InlineKind.strong);
    expect(strong, hasLength(1));
    expect(strong[0].children.map((c) => c.kind), [
      InlineKind.text,
      InlineKind.emphasis,
      InlineKind.text,
      InlineKind.highlight,
    ]);
  });

  test('code spans: content, double backticks, no parsing inside', () {
    const s = 'use `a*b*` and ``x`y`` and ` padded `';
    final n = inl(s);
    expect(contents(s, n, InlineKind.code), ['a*b*', 'x`y', 'padded']);
    expect(markerTexts(s, all(n, InlineKind.code)[1]), ['``', '``']);
    expect(all(n, InlineKind.emphasis), isEmpty);
    expect(all(inl('`unclosed'), InlineKind.code), isEmpty);
    checkInvariants(s, n, 0, s.length);
  });

  test('inline math and currency heuristics', () {
    const s = r'$x^2$ and $$y$$ and \$no$';
    final n = inl(s);
    expect(contents(s, n, InlineKind.math), ['x^2', 'y']);
    expect(markerTexts(s, all(n, InlineKind.math)[0]), [r'$', r'$']);
    expect(all(inl(r'Prices: $5 and $10.'), InlineKind.math), isEmpty);
    expect(all(inl(r'$ spaced $'), InlineKind.math), isEmpty);
  });

  test('inline comments hide tags', () {
    const s = 'a %%hidden #t%% b';
    final n = inl(s);
    expect(contents(s, n, InlineKind.comment), ['hidden #t']);
    expect(all(n, InlineKind.tag), isEmpty);
  });

  test('links and images with titles and nested formatting', () {
    const s = '[text **b**](https://x.com "T") ![alt](img.png) [a](<my file.md>) [no link] [x](';
    final n = inl(s);
    final links = all(n, InlineKind.link);
    expect(links, hasLength(2));
    expect((links[0].url, links[0].title), ('https://x.com', 'T'));
    expect(links[0].children.map((c) => c.kind), [InlineKind.text, InlineKind.strong]);
    expect(markerTexts(s, links[0]), ['[', '](https://x.com "T")']);
    expect(str(s, links[0].content), 'text **b**');
    expect((links[1].url, links[1].title), ('my file.md', null));
    final img = all(n, InlineKind.image).single;
    expect((img.url, img.title), ('img.png', null));
    expect(markerTexts(s, img), ['![', '](img.png)']);
    checkInvariants(s, n, 0, s.length);
  });

  test('wikilinks, headings, blocks, aliases, embeds', () {
    const s =
        r'[[Note]] [[Folder/Note#Head|Alias]] [[#Local]] [[Note#^blk]] ![[img.png|300]] '
        r'[[a\|b]] [[]] [[ope';
    final n = inl(s);
    final targets = [
      for (final x in walkAll(n))
        if (x.target != null) x.target,
    ];
    expect(targets, const [
      WikiTarget('Note'),
      WikiTarget('Folder/Note', heading: 'Head', alias: 'Alias'),
      WikiTarget('', heading: 'Local'),
      WikiTarget('Note', blockId: 'blk'),
      WikiTarget('img.png', alias: '300'),
      WikiTarget('a', alias: 'b'),
    ]);
    final links = all(n, InlineKind.wikiLink);
    expect(markerTexts(s, links[0]), ['[[', ']]']);
    expect(str(s, links[0].content), 'Note');
    expect(markerTexts(s, links[1]), ['[[Folder/Note#Head|', ']]']);
    expect(str(s, links[1].content), 'Alias');
    expect(markerTexts(s, links[4]), [r'[[a\|', ']]']);
    expect(markerTexts(s, all(n, InlineKind.embed).single), ['![[', ']]']);
    expect(const WikiTarget('a', heading: 'h'), isNot(const WikiTarget('a')));
    checkInvariants(s, n, 0, s.length);
  });

  test('tags: nested, unicode, not numbers, not mid-word, not in code', () {
    const s = '#tag #area/sub #123 a#b `#code` #2026-goals #日本語 (#paren) #with_under';
    final n = inl(s);
    expect(names(n, InlineKind.tag), ['tag', 'area/sub', '2026-goals', '日本語', 'with_under']);
    expect(str(s, all(n, InlineKind.tag)[0].range), '#tag');
    expect(str(s, all(n, InlineKind.tag)[0].content), 'tag');
    expect(names(inl('#a.b #c, #d!'), InlineKind.tag), ['a', 'c', 'd']);
  });

  test('footnote references, labeled and inline', () {
    const s = 'x[^1] y^[inline *e*]';
    final refs = all(inl(s), InlineKind.footnoteRef);
    expect(refs.map((r) => r.name), ['1', null]);
    expect(refs[1].children.map((c) => c.kind), [InlineKind.text, InlineKind.emphasis]);
    expect(markerTexts(s, refs[1]), ['^[', ']']);
  });

  test('safe inline HTML subset only', () {
    final n = inl('<kbd>Ctrl</kbd> <script>x</script> <br/> <span style="color:red">r</span>');
    expect(names(n, InlineKind.html), ['kbd', '/kbd', 'br', 'span', '/span']);
  });

  test('autolinks and bare URLs with trailing punctuation', () {
    const s =
        '<https://a.com> see https://b.com/x_(y). and (https://c.com) <me@x.org> '
        'nothttps://d.com';
    final n = inl(s);
    expect(
      [for (final a in all(n, InlineKind.autolink)) a.url],
      ['https://a.com', 'https://b.com/x_(y)', 'https://c.com', 'me@x.org'],
    );
    expect(markerTexts(s, all(n, InlineKind.autolink)[0]), ['<', '>']);
  });

  test('backslash escapes', () {
    const s = r'\*not\* \[[x]]';
    final n = inl(s);
    expect(all(n, InlineKind.emphasis), isEmpty);
    expect(all(n, InlineKind.wikiLink), isEmpty);
    final escaped = [
      for (final t in all(n, InlineKind.text))
        if (t.markers.isNotEmpty) t,
    ];
    expect(escaped.map((t) => str(s, t.content)), ['*', '*', '[']);
  });

  test('emoji and surrogate pairs keep exact UTF-16 ranges', () {
    const s = '😀 **b** [[👋 Hi]] #tag/😀';
    final n = inl(s);
    final strong = all(n, InlineKind.strong).single;
    expect(strong.range, const SourceRange(3, 8));
    expect(str(s, strong.range), '**b**');
    expect(all(n, InlineKind.wikiLink).single.target!.target, '👋 Hi');
    expect(str(s, all(n, InlineKind.tag).single.range), '#tag/😀');
    checkInvariants(s, n, 0, s.length);
  });

  group('block ids', () {
    test('trailing and standalone', () {
      const s = 'Some text ^abc-1';
      final n = inl(s, blockId: true);
      expect(n.map((x) => x.kind), [InlineKind.text, InlineKind.blockId]);
      expect(str(s, n[0].range), 'Some text');
      expect(n[1].name, 'abc-1');
      expect(str(s, n[1].range), '^abc-1');
      expect(inl('^list-id', blockId: true).single.name, 'list-id');
    });

    test('only after a space, and only when asked', () {
      expect(all(inl('price is 5^2', blockId: true), InlineKind.blockId), isEmpty);
      expect(all(inl('text ^id'), InlineKind.blockId), isEmpty);
      expect(all(inl('text ^id  ', blockId: true), InlineKind.blockId), hasLength(1));
    });
  });

  test('a range of a longer string: offsets stay in the source, flanking stops at the bounds', () {
    const s = 'xx*a*yy';
    final n = parseInline(s, 2, 5);
    expect(all(n, InlineKind.emphasis).single.range, const SourceRange(2, 5));
    checkInvariants(s, n, 2, 5);
  });

  test('EdgeCases fixture: no inlines in code; callout lines; table cells', () {
    final text = fixture('EdgeCases.md');
    final blocks = splitBlocks(text);
    var offset = 0;
    final tags = <String?>[], targets = <String>[];
    for (final b in blocks) {
      if (!b.kind.isWhole) {
        final n = parseInline(text, offset + b.prefixLength, offset + b.contentEnd);
        tags.addAll(names(n, InlineKind.tag));
        targets.addAll([for (final w in all(n, InlineKind.wikiLink)) w.target!.target]);
      }
      if (b.kind == BlockKind.table) {
        final t = parseTable(b)!;
        List<InlineKind> cell(SourceRange c) => [
          for (final x in parseInline(b.source, c.start, c.end)) x.kind,
        ];
        expect(cell(t.rows[0].cells[1]), [InlineKind.code]);
        expect(cell(t.rows[1].cells[0]), [InlineKind.wikiLink]);
        expect(cell(t.rows[1].cells[1]), [InlineKind.highlight]);
        targets.add(
          parseInline(b.source, t.rows[1].cells[0].start, t.rows[1].cells[0].end).single.target!.target,
        );
      }
      offset += b.source.length;
    }
    expect(tags, ['in-callout', 'tag/😀']);
    expect(targets, ['Deep Link', 'Link']);
  });
}
