import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'edit_support.dart';

// The toolbar's lit buttons (internal 404). A button is lit exactly when its command
// would take that formatting away.

ActiveFormats formats(String marked) {
  final (text, sel) = parseMarked(marked);
  return engine.formats(text, sel);
}

Set<InlineStyle> inline(String marked) => formats(marked).inline;

void main() {
  group('inline styles', () {
    for (final (marked, expected) in const [
      ('a **wo‸rd** b', {InlineStyle.bold}),
      ('a **«word»** b', {InlineStyle.bold}),
      ('«a **word» b**', <InlineStyle>{}),
      ('a **word**‸ b', <InlineStyle>{}), // right after: a toggle starts new bold
      ('‸**word**', <InlineStyle>{}),
      ('***b‸oth***', {InlineStyle.bold, InlineStyle.italic}),
      ('~~gone‸~~ ==hi== `c` \$x\$', {InlineStyle.strikethrough}),
      ('==h‸i==', {InlineStyle.highlight}),
      ('run `l‸s`', {InlineStyle.code}),
      (r'$x‸^2$', {InlineStyle.math}),
      ('see [[No‸te]]', {InlineStyle.wikilink}),
      ('plain te‸xt', <InlineStyle>{}),
      // The empty pair a toggle just typed.
      ('a **‸**b', {InlineStyle.bold}),
      ('*‸*', {InlineStyle.italic}),
      ('[[‸]]', {InlineStyle.wikilink}),
      (r'$‸$', {InlineStyle.math}),
      ('***‸***', <InlineStyle>{}),
    ]) {
      test(marked, () => expect(inline(marked), expected));
    }
  });

  group('the block type of the lines', () {
    for (final (marked, expected) in const [
      ('plain te‸xt', BlockType.paragraph),
      ('## Ti‸tle', BlockType.heading(2)),
      ('###### s‸ix', BlockType.heading(6)),
      ('- on‸e\n- two', BlockType.bulletList),
      ('1. on‸e', BlockType.numberedList),
      ('- [ ] t‸ask', BlockType.taskList),
      ('- [x] d‸one', BlockType.taskList),
      ('«- one\n- two»', BlockType.bulletList),
      ('«- one\n\n- two»', BlockType.bulletList), // blank lines don't count
      ('«- one\n1. two»', null), // mixed
      ('«# a\ntext»', null),
      ('‸', BlockType.paragraph), // an empty line is text
      ('a\n‸\nb', BlockType.paragraph),
      ('> ## quo‸ted', BlockType.heading(2)),
    ]) {
      test(marked.replaceAll('\n', r'\n'), () => expect(formats(marked).block, expected));
    }
  });

  test('quotes and callouts are quoted', () {
    expect(formats('> a qu‸ote').quoted, isTrue);
    expect(formats('> [!note] Title\n> bo‸dy').quoted, isTrue);
    expect(formats('not ‸quoted\n\n> q').quoted, isFalse);
  });

  test('a link', () {
    expect(formats('[la‸bel](https://x.y)').link, isTrue);
    expect(formats('[label](https://x.y)‸').link, isFalse);
  });

  test('a fenced block lights nothing', () {
    expect(formats('```\n**co‸de**\n```'), const ActiveFormats(verbatim: true));
    expect(formats('\$\$\nx‸\n\$\$').verbatim, isTrue);
    expect(formats('---\ntags: ‸a\n---\n').verbatim, isTrue);
    expect(formats('    ind‸ented').verbatim, isFalse, reason: 'its marker is four spaces: a line as any');
  });

  test('no style, link or task goes into a code block', () {
    for (final style in InlineStyle.values) {
      expect(run(ToggleInline(style), '```\nco«de»\n```'), isNull, reason: '$style');
      expect(run(ToggleInline(style), '```\nco‸de\n```'), isNull, reason: '$style');
    }
    expect(run(const InsertLink(), '```\nco«de»\n```'), isNull);
    expect(run(const ToggleTask(), '```\nco‸de\n```'), isNull);
  });

  test('a code block among the lines selected stays as it is', () {
    const marked = '«one\n\n```\ncode\n```\n\ntwo»';
    expect(run(const ToggleInline(InlineStyle.bold), marked), '«**one**\n\n```\ncode\n```\n\n**two**»');
    expect(run(const TurnInto(BlockType.bulletList), marked), contains('- one\n\n```\ncode\n```\n\n- two'));
  });

  test('the block’s own Turn Into takes its fences away', () {
    expect(run(const TurnInto(BlockType.paragraph), '```\nco‸de\n```'), 'co‸de');
  });

  test('what is lit is what the command removes', () {
    for (final (style, marked) in const [
      (InlineStyle.bold, 'a **wo‸rd** b'),
      (InlineStyle.code, 'run `l‸s`'),
      (InlineStyle.bold, 'a **‸**b'),
    ]) {
      expect(inline(marked), contains(style));
      final (text, sel) = parseMarked(marked);
      final after = engine.apply(ToggleInline(style), text, sel)!;
      final (t2, s2) = (after.applyTo(text), after.selection);
      expect(engine.formats(t2, s2).inline, isNot(contains(style)), reason: marked);
    }
    for (final (type, marked) in const [
      (BlockType.heading(2), '## Ti‸tle'),
      (BlockType.bulletList, '- on‸e'),
    ]) {
      final (text, sel) = parseMarked(marked);
      final after = engine.apply(TurnInto(type), text, sel)!;
      expect(engine.formats(after.applyTo(text), after.selection).block, BlockType.paragraph);
    }
  });

  test('the blocks the editor keeps give the same answer', () {
    const text = '# Plan\n\n- [ ] **task** one\n\n> quoted\n';
    final blocks = splitBlocks(text);
    for (var o = 0; o <= text.length; o++) {
      final sel = SourceRange.at(o);
      expect(engine.formats(text, sel, blocks: blocks), engine.formats(text, sel), reason: '$o');
    }
  });

  group('a toggle in the empty pair it typed takes it away', () {
    for (final (style, input, expected) in const [
      (InlineStyle.bold, 'a **‸**b', 'a ‸b'),
      (InlineStyle.italic, '*‸*', '‸'),
      (InlineStyle.code, 'x `‸`', 'x ‸'),
      (InlineStyle.wikilink, 'see [[‸]]', 'see ‸'),
      // Another style's pair: wrapped in this one's.
      (InlineStyle.italic, '**‸**', '***‸***'),
      (InlineStyle.bold, '*‸*', '***‸***'),
    ]) {
      test('$style $input', () => expect(run(ToggleInline(style), input), expected));
    }
  });
}
