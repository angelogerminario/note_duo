/// A generated vault of Obsidian notes (seeded, so every run is the same): what the tests and
/// timings read, never anyone's real notes. Notes mix every construct a real vault has —
/// frontmatter, headings, lists, tasks with custom states and dates, quotes, callouts, fences,
/// math, tables, footnotes, comments, HTML, embeds, Unicode, CRLF — and record what their
/// metadata must hold. Decoys (links, tags, tasks, block ids inside code, math and comments)
/// must not be counted.
///
/// Not exported by `obsidian_md.dart`: import `package:obsidian_md/mock_vault.dart`.
library;

import 'dart:math';

final class Expected {
  int wikiLinks = 0, embeds = 0, tasks = 0, headings = 0, dues = 0;
  final tags = <String>{}; // lower case
  final blockIds = <String>[];
  final aliases = <String>[];

  /// Edge notes only promise the invariants (no counts).
  bool exact = true;
}

final class MockNote {
  MockNote(this.path, this.text, this.expected);
  final String path, text;
  final Expected expected;
}

List<MockNote> mockVault({int seed = 2026, int count = 300}) {
  final g = _Gen(Random(seed));
  return [for (var i = 0; i < count; i++) g.note(i), ...g.edgeNotes()];
}

const _names = [
  'Duo',
  'Plan',
  'Meeting notes',
  'Reading list',
  'Ideas',
  'Café',
  '東京',
  'Résumé',
  'Roadmap 2026',
  '🚀 Launch',
];
const _folders = ['', 'Daily/', 'Projects/Duo/', 'Archive/2025/', 'Notes/Ψ/'];
const _tags = ['work', 'project/duo', 'idea', 'reading', 'todo/later', 'review-2026', 'Travel'];
const _words = [
  'the',
  'note',
  'fold',
  'hinge',
  'sync',
  'merge',
  'pencil',
  'draw',
  'canvas',
  'block',
  'quiet',
  'river',
  'naïve',
  'façade',
  'Straße',
  '日本語',
  'текст',
  'مرحبا',
  'שלום',
  '😀',
  '👩‍💻',
  '🇯🇵',
  'éclair',
  'zero​width',
];

final class _Gen {
  _Gen(this.r);
  final Random r;
  int _ids = 0;

  T pick<T>(List<T> list) => list[r.nextInt(list.length)];
  bool chance(int percent) => r.nextInt(100) < percent;
  String words(int n) => [for (var i = 0; i < n; i++) pick(_words)].join(' ');
  String id() => 'id${(++_ids).toRadixString(36)}x';

  MockNote note(int i) {
    final e = Expected();
    final parts = <String>[];
    if (chance(60)) parts.add(frontmatter(e));
    final sections = 3 + r.nextInt(i % 25 == 0 ? 120 : 12); // a few long notes
    for (var s = 0; s < sections; s++) {
      parts.add(switch (r.nextInt(16)) {
        0 || 1 => heading(e),
        2 || 3 || 4 => paragraph(e),
        5 => bullets(e),
        6 => tasks(e),
        7 => ordered(e),
        8 => quote(e),
        9 => callout(e),
        10 => code(),
        11 => math(),
        12 => table(e),
        13 => comment(),
        14 => footnotes(e),
        _ => pick([html, rule, embeds, unicode, longLine])(e),
      });
    }
    var text = parts.join('\n\n');
    if (chance(70)) text += '\n';
    // Line endings: mostly LF, some CRLF (Windows), a few mixed.
    final ending = r.nextInt(20);
    if (ending < 2) text = text.replaceAll('\n', '\r\n');
    if (ending == 2) {
      final lines = text.split('\n');
      text = [
        for (var i = 0; i < lines.length; i++)
          i < lines.length - 1 && chance(50) ? '${lines[i]}\r' : lines[i],
      ].join('\n');
    }
    return MockNote('${pick(_folders)}${pick(_names)} $i.md', text, e);
  }

  String frontmatter(Expected e) {
    final tags = {for (var i = 0; i < 1 + r.nextInt(3); i++) pick(_tags)}.toList();
    final aliases = [for (var i = 0; i < r.nextInt(3); i++) 'Alias ${id()}'];
    e.tags.addAll(tags.map((t) => t.toLowerCase()));
    e.aliases.addAll(aliases);
    final inline = chance(50);
    return [
      '---',
      'title: ${pick(_names)}',
      if (aliases.isNotEmpty)
        inline ? 'aliases: [${aliases.join(', ')}]' : 'aliases:\n${aliases.map((a) => '  - $a').join('\n')}',
      inline ? 'tags: [${tags.join(', ')}]' : 'tags:\n${tags.map((t) => '  - $t').join('\n')}',
      'date: 2026-11-${10 + r.nextInt(18)}',
      'rating: ${r.nextInt(50) / 10}',
      'done: ${chance(50)}',
      if (chance(30)) 'cssclasses: wide',
      if (chance(20)) 'description: "Quoted: with a colon"',
      '---',
    ].join('\n');
  }

  String heading(Expected e) {
    e.headings++;
    final level = 1 + r.nextInt(6);
    return '${'#' * level} ${pick(_names)} ${words(2)}${chance(15) ? ' ${'#' * level}' : ''}';
  }

  /// Inline content: counted links and tags, decoys inside code, math and comments.
  String inline(Expected e) {
    final out = [words(1)]; // a line starting with `%%` or `#` would be another block
    for (var i = 0; i < 2 + r.nextInt(6); i++) {
      out.add(switch (r.nextInt(18)) {
        0 => '**${words(2)}**',
        1 => '*${words(1)}*',
        2 => '~~${words(2)}~~',
        3 => '==${words(1)}==',
        4 => '`code [[NotALink]] #notatag`',
        5 => () {
          e.wikiLinks++;
          return pick([
            '[[${pick(_names)}]]',
            '[[Folder/${pick(_names)}|an alias]]',
            '[[${pick(_names)}#Heading]]',
            '[[${pick(_names)}#^abc]]',
          ]);
        }(),
        6 => () {
          e.embeds++;
          return pick(['![[pic ${id()}.png|300]]', '![[${pick(_names)}#Section]]', '![[Diagram.canvas]]']);
        }(),
        7 => () {
          final t = pick(_tags);
          e.tags.add(t.toLowerCase());
          return '#$t';
        }(),
        8 => '[a link](https://example.com/path?q=1&b=2)',
        9 => '<https://obsidian.md>',
        10 => r'$a [[NotALink]] + x^2$',
        11 => '%%inline [[NotALink]] #notatag%%',
        12 => '[^${1 + r.nextInt(3)}]',
        13 => '<kbd>Cmd</kbd>',
        _ => words(1 + r.nextInt(6)),
      });
    }
    return out.join(' ');
  }

  String paragraph(Expected e) {
    final lines = [for (var i = 0; i < 1 + r.nextInt(3); i++) inline(e)];
    if (chance(20)) {
      final blockId = id();
      e.blockIds.add(blockId);
      lines[lines.length - 1] += ' ^$blockId';
    }
    return lines.join(chance(20) ? '  \n' : '\n');
  }

  String bullets(Expected e) {
    final indent = pick(['  ', '    ', '\t']);
    return [
      for (var i = 0; i < 2 + r.nextInt(5); i++)
        '${indent * r.nextInt(i == 0 ? 1 : 3)}${pick(['-', '*', '+'])} ${inline(e)}',
    ].join('\n');
  }

  String tasks(Expected e) {
    final indent = pick(['  ', '\t']);
    final lines = <String>[];
    for (var i = 0; i < 1 + r.nextInt(6); i++) {
      e.tasks++;
      final due = chance(40);
      if (due) e.dues++;
      final depth = i == 0 ? 0 : r.nextInt(2);
      lines.add(
        '${indent * depth}${pick(['-', '*', '1.'])} [${pick([' ', 'x', 'X', '/', '-', '>', '?'])}] ${words(3)}'
        '${due ? ' 📅 2026-12-0${1 + r.nextInt(9)}' : ''}${chance(30) ? ' ${pick(['⏫', '🔼', '🔽'])}' : ''}'
        '${chance(20) ? ' ✅ 2026-11-20' : ''}',
      );
    }
    return lines.join('\n');
  }

  String ordered(Expected e) => [
    for (var i = 1; i <= 2 + r.nextInt(4); i++) '$i${pick(['.', ')'])} ${inline(e)}',
  ].join('\n');

  String quote(Expected e) =>
      [for (var i = 0; i < 1 + r.nextInt(3); i++) '${chance(20) ? '> >' : '>'} ${inline(e)}'].join('\n');

  String callout(Expected e) {
    final header =
        '> [!${pick(['note', 'tip', 'warning', 'todo', 'info', 'quote'])}]${pick(['', '-', '+'])} ${words(2)}';
    return [
      header,
      for (var i = 0; i < 1 + r.nextInt(3); i++) '> ${inline(e)}',
      if (chance(40)) ...['> - ${words(2)}', '>   - ${inline(e)}'],
    ].join('\n');
  }

  String code() {
    const decoy = '[[NotALink]] #notatag\n- [ ] not a task ^notanid\n# not a heading\n%% not a comment %%';
    return switch (r.nextInt(4)) {
      0 => '```${pick(['dart', 'swift', 'js', ''])}\nfinal x = 1; // $decoy\n```',
      1 => '~~~\n$decoy\n~~~',
      2 => '````md\n```\n$decoy\n```\n````',
      _ => '```dataview\nTABLE file.name FROM #notatag\n```',
    };
  }

  String math() =>
      r'$$'
      '\n'
      r'\int_0^1 x\,dx \quad [[NotALink]] \# notatag'
      '\n'
      r'$$';

  String table(Expected e) {
    String cell() {
      if (chance(25)) {
        e.wikiLinks++;
        return '[[${pick(_names)}]]';
      }
      return pick([words(1), r'a \| b', '`code`', '**bold**', '']);
    }

    final columns = 2 + r.nextInt(3);
    String row(String Function() c) => '| ${[for (var i = 0; i < columns; i++) c()].join(' | ')} |';
    return [
      row(() => words(1)),
      row(() => pick(['---', ':--', ':-:', '--:'])),
      for (var i = 0; i < 1 + r.nextInt(4); i++) row(cell),
    ].join('\n');
  }

  String comment() => '%%\nA private note: [[NotALink]] #notatag\n- [ ] not a task\n%%';

  String footnotes(Expected e) =>
      [for (var i = 1; i <= 1 + r.nextInt(2); i++) '[^$i]: ${inline(e)}'].join('\n');

  String html(Expected e) => pick([
    '<details>\n<summary>More</summary>\n<p>${words(3)}</p>\n</details>',
    '<div align="center">\n<img src="pic.png" width="200">\n</div>',
  ]);

  String rule(Expected e) => pick(['---', '***', '___', '- - -']);

  String embeds(Expected e) {
    e.embeds += 2;
    return '![[Scan ${id()}.pdf#page=3]]\n![[${pick(_names)}]]';
  }

  String unicode(Expected e) => [
    'Mixed scripts: ${words(8)}',
    'RTL: مرحبا بالعالم and עברית; CJK: 東京の天気は晴れ; combining: é ä',
    'Emoji: 👨‍👩‍👧‍👦 🏳️‍🌈 🇫🇷 1️⃣ and ✍🏽.',
  ].join('\n');

  String longLine(Expected e) => [for (var i = 0; i < 400; i++) pick(_words)].join(' ');

  /// Files a vault ends up with that no generator above writes: only invariants are checked.
  List<MockNote> edgeNotes() {
    MockNote edge(String name, String text) => MockNote('Edge/$name.md', text, Expected()..exact = false);
    final e = Expected();
    return [
      edge('Empty', ''),
      edge('Blank lines', '\n\n\n'),
      edge('Only frontmatter', '---\ntitle: x\n---'),
      edge('Unclosed frontmatter', '---\ntitle: x\n# Heading\ntext'),
      edge('Unclosed fence', '# Title\n\n```js\nconsole.log([[x]])\n\n- [ ] after'),
      edge('Unclosed comment', 'before %% open\n\n%%\nstill open'),
      edge('No final newline', 'last line [[Link]]'),
      edge('Lone CR', 'one\rtwo\r\rthree [[x]]\r'),
      edge('Tabs and spaces', '\t- a\n  \t- b\n\t\t- [ ] c\n    code?'),
      edge('Setext-like', 'Title\n===\n\nSub\n---\ntext'),
      edge(
        'No blank lines',
        [paragraph(e), bullets(e), quote(e), table(e), code(), callout(e), heading(e), tasks(e)].join('\n'),
      ),
      edge('Trailing spaces', 'a  \nb\t\n  \n'),
      edge('Long', List.filled(3000, 'line [[Link]] #tag with ==mark== and `code`').join('\n')),
    ];
  }
}
