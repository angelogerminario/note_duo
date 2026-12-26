// Notes from outside made to take forever: thousands of things opened and never closed. Each is read in
// the time a long note takes; a budget that never cuts what a person writes sees to it.
import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

void main() {
  const n = 60000;
  String rep(String s) => s * (n ~/ s.length);
  String runs(String c, String between, {String before = ''}) =>
      [for (var i = 1; i < 340; i++) '$before${c * i}'].join(between);

  final texts = {
    'fences': rep('```a\n'),
    'longer and longer fences': runs('`', '\n'),
    'fences in quotes': rep('> ~~~a\n'),
    'math blocks': rep('\$\$ a\n'),
    'math blocks in quotes': rep('> \$\$ a\n'),
    'comments': rep('%% a\n'),
    'brackets': rep('['),
    'pictures': rep('!['),
    'nested brackets': '${'[' * (n ~/ 2)}${']' * (n ~/ 2)}',
    'links': rep('[a]('),
    'link titles': rep('[a](b "'),
    'labels': rep('[a]['),
    'note links': rep('[[a '),
    'footnotes': rep('^['),
    'footnote labels': rep('[^a'),
    'math': rep(r'$a '),
    'code': runs('`', 'a'),
    'brackets and code': rep('[`'),
    'brackets and more code': runs('`', 'a', before: '['),
    'tags': rep('<b a="'),
    'addresses': rep('<http:a'),
    'emphasis': rep('a*b_'),
    'web addresses': rep('www.a_'),
    'emails': rep('a.b@'),
  };
  for (final MapEntry(key: name, value: text) in texts.entries) {
    test('$name never closed', () {
      final clock = Stopwatch()..start();
      extractMetadata(text);
      expect(splitBlocks(text).map((b) => b.source).join(), text);
      // Some 50 ms each; a slow, busy machine has room.
      expect(clock.elapsed, lessThan(const Duration(seconds: 3)));
    });
  }

  test('an end found late still ends the fence that fits it', () {
    final kinds = splitBlocks('```a\nx\n````\ny\n').map((b) => (b.kind, b.closed)).toList();
    expect(kinds.first, (BlockKind.code, true));
    // Nothing ends the long fence, the short one under it has an end.
    final later = splitBlocks('````a\n```b\nx\n```\n');
    expect(later.map((b) => (b.source, b.closed)).take(2), [('````a\n', false), ('```b\nx\n```\n', true)]);
    // In a quote only as far as the quote goes.
    final quoted = splitBlocks('> ```a\n\n> ```b\n> ```\n');
    expect(quoted.where((b) => b.kind == BlockKind.code).map((b) => b.closed), [false, true]);
  });

  test('a long line with one bracket too many keeps its links', () {
    final line = '[ ${'some words [a link](https://example.com) and **more** ' * 400}';
    final links = parseInline(line).expand((n) => n.walk).where((n) => n.kind == InlineKind.link);
    expect(links, hasLength(400));
  });
}
