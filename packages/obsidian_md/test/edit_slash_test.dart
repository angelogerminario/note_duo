import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'edit_support.dart';

// Slash templates, autocomplete and embeds put into a note.

/// Marked input uses «/query» for the typed query.
String? insert(SlashTemplate template, String marked) {
  final (text, sel) = parseMarked(marked);
  final r = engine.apply(InsertTemplate(template, sel), text, SourceRange.at(sel.end));
  return r == null ? null : renderMarked(r.applyTo(text), r.selection);
}

EditResult? templateResult(SlashTemplate template, SourceRange query, String text) =>
    engine.apply(InsertTemplate(template, query), text, SourceRange.at(query.end));

void main() {
  group('slash templates', () {
    test('line templates on an empty line', () {
      expect(insert(const SlashTemplate.heading(1), '«/h1»'), '# ‸');
      expect(insert(const SlashTemplate.heading(2), '«/h»'), '## ‸');
      expect(insert(SlashTemplate.bulletList, '«/bul»'), '- ‸');
      expect(insert(SlashTemplate.numberedList, '«/num»'), '1. ‸');
      expect(insert(SlashTemplate.taskList, '«/task»'), '- [ ] ‸');
      expect(insert(SlashTemplate.quote, '«/quote»'), '> ‸');
      expect(insert(const SlashTemplate.callout('tip'), '«/tip»'), '> [!tip]\n> ‸');
    });

    test('line templates convert text', () {
      expect(insert(const SlashTemplate.heading(1), 'Title «/h1»'), '# Title ‸');
      expect(insert(SlashTemplate.taskList, 'buy milk«/task»'), '- [ ] buy milk‸');
      expect(insert(const SlashTemplate.callout('note'), 'body «/note»'), '> [!note]\n> body ‸');
    });

    test('block templates', () {
      expect(insert(const SlashTemplate.codeBlock(), '«/code»'), '```\n‸\n```');
      expect(insert(const SlashTemplate.codeBlock('swift'), '«/code»'), '```swift\n‸\n```');
      expect(insert(SlashTemplate.mathBlock, '«/math»'), '\$\$\n‸\n\$\$');
      expect(insert(SlashTemplate.mermaid, '«/mer»'), '```mermaid\ngraph TD\n    A[Start] --> B[End]‸\n```');
      expect(insert(SlashTemplate.table, '«/table»'), '| «Column 1» | Column 2 |\n| --- | --- |\n|  |  |');
      expect(insert(SlashTemplate.divider, '«/div»'), '---\n‸');
    });

    test('a block template after text', () {
      expect(insert(const SlashTemplate.codeBlock(), 'Intro «/code»'), 'Intro \n\n```\n‸\n```');
    });

    test('a divider under a paragraph keeps a blank line', () {
      expect(insert(SlashTemplate.divider, 'para\n«/div»'), 'para\n\n---\n‸');
    });

    test('a block template keeps the next line separate', () {
      expect(insert(SlashTemplate.mathBlock, '«/math»\nnext'), '\$\$\n‸\n\$\$\n\nnext');
    });

    test('templates inside quotes', () {
      expect(insert(const SlashTemplate.codeBlock(), '> «/code»'), '> ```\n> ‸\n> ```');
      expect(insert(SlashTemplate.bulletList, '> «/b»'), '> - ‸');
    });

    test('inline templates', () {
      expect(insert(SlashTemplate.noteLink, 'see «/link»'), 'see [[‸]]');
      expect(insert(SlashTemplate.embed, '«/embed»'), '![[‸]]');
      expect(insert(const SlashTemplate.date(LocalDate(2026, 11, 9)), 'on «/today»'), 'on 2026-11-09‸');
    });

    test('drawing and image ask the host', () {
      final r1 = templateResult(SlashTemplate.drawing, const SourceRange(0, 5), '/draw');
      expect(r1?.pending, const PendingAction(PendingKind.createDrawing, 0));
      expect(r1?.applyTo('/draw'), '');
      final r2 = templateResult(SlashTemplate.image, const SourceRange(5, 9), 'Text /img');
      expect(r2?.pending, const PendingAction(PendingKind.pickImage, 7));
      expect(r2?.applyTo('Text /img'), 'Text \n\n');
      final r3 = templateResult(SlashTemplate.camera, const SourceRange(5, 12), 'Text /camera');
      expect(r3?.pending, const PendingAction(PendingKind.takePhoto, 7), reason: 'as an image is');
      expect(r3?.applyTo('Text /camera'), 'Text \n\n');
    });

    test('canvas templates ask the host', () {
      final r1 = templateResult(SlashTemplate.newCanvas, const SourceRange(0, 7), '/canvas');
      expect(r1?.pending, const PendingAction(PendingKind.createCanvas, 0));
      expect(r1?.applyTo('/canvas'), '');
      final r2 = templateResult(SlashTemplate.embedCanvas, const SourceRange(5, 12), 'Text /canvas');
      expect(r2?.pending, const PendingAction(PendingKind.pickCanvas, 7));
      final titles = filterSlashItems(
        slashItems(const LocalDate(2026, 11, 14)),
        'canvas',
      ).map((i) => i.title);
      expect(titles.take(2), ['New Canvas', 'Pick Canvas']);
    });

    test('an embed goes on its own line', () {
      expect(engine.insertEmbed('d.svg', 0, '').applyTo(''), '![[d.svg]]\n\n');
      expect(engine.insertEmbed('d.svg', 3, 'abcdef').applyTo('abcdef'), 'abcdef\n\n![[d.svg]]\n\n');
      expect(engine.insertEmbed('d.svg', 4, 'abc\n\nx').applyTo('abc\n\nx'), 'abc\n\n![[d.svg]]\n\nx');
    });

    test('several embeds go on their own lines, as one edit', () {
      final r = engine.insertEmbeds(['a.png', 'b.pdf'], 2, 'Hi there');
      expect(r.edits, hasLength(1));
      expect(r.applyTo('Hi there'), 'Hi there\n\n![[a.png]]\n\n![[b.pdf]]\n\n');
      expect(r.selection.start, 'Hi there\n\n![[a.png]]\n\n![[b.pdf]]\n\n'.length);
    });

    test("yesterday's and tomorrow's dates, across a year's end", () {
      SlashTemplate dateOf(String id, LocalDate today) =>
          slashItems(today).singleWhere((i) => i.id == id).template;
      String insert(String id, LocalDate today) =>
          templateResult(dateOf(id, today), const SourceRange(0, 4), '/day')!.applyTo('/day');
      expect(insert('yesterday', const LocalDate(2026, 1, 1)), '2025-12-31');
      expect(insert('tomorrow', const LocalDate(2026, 12, 31)), '2027-01-01');
      expect(insert('date', const LocalDate(2026, 12, 31)), '2026-12-31');
      expect(insert('tomorrow', const LocalDate(2028, 2, 28)), '2028-02-29', reason: 'a leap year');
      expect(insert('yesterday', const LocalDate(2027, 3, 1)), '2027-02-28');
    });

    test('catalog filtering', () {
      final items = slashItems(const LocalDate(2026, 1, 1));
      expect(filterSlashItems(items, ''), hasLength(items.length));
      expect(filterSlashItems(items, 'h1').first.id, 'h1');
      expect(filterSlashItems(items, 'head').first.id, 'h1');
      expect(filterSlashItems(items, 'todo').first.id, 'task');
      expect(filterSlashItems(items, 'warn').first.id, 'callout-warning');
      expect(filterSlashItems(items, 'latex').first.id, 'math');
      // The names things had before are still found.
      for (final (query, id) in [
        ('bulleted', 'bullet'),
        ('numbered list', 'numbered'),
        ('mermaid', 'mermaid'),
        ('math', 'math'),
        ('image', 'image'),
        ('take photo', 'camera'),
        ('embed canvas', 'canvas-embed'),
        ('link to note', 'link'),
        ("today's", 'date'),
        ('h6', 'h6'),
      ]) {
        expect(filterSlashItems(items, query).first.id, id, reason: query);
      }
      expect(filterSlashItems(items, 'zzzz'), isEmpty);
      expect(filterSlashItems(items, 'date').first.id, 'date', reason: "today's comes first");
      expect(filterSlashItems(items, 'yes').first.id, 'yesterday');
      expect(filterSlashItems(items, 'tomorrow').first.id, 'tomorrow');
      expect(filterSlashItems(items, 'camera').first.id, 'camera');
      expect(filterSlashItems(items, 'take').first.id, 'camera');
      expect(filterSlashItems(items, 'photo').first.id, 'image', reason: 'the library first');
      expect(items.map((i) => i.id).toSet(), hasLength(items.length));
    });
  });

  group('autocomplete', () {
    test('links', () {
      final c = context('see [[Pro‸')!;
      expect(c.kind, AutocompleteKind.link);
      expect(c.query, 'Pro');
      expect(c.queryRange, const SourceRange(6, 9));
      expect(c.triggerRange, const SourceRange(4, 9));
      expect(context('[[‸]]')?.query, '');
      expect(context('![[img‸')?.kind, AutocompleteKind.embed);
      expect(context('![[img‸')?.triggerRange.start, 0);
      expect(context('[[Note#Hea‸')?.query, 'Note#Hea');
      expect(context('[[Note|ali‸'), isNull);
      expect(context('[[done]] after‸'), isNull);
      expect(context('[[a]] [[b‸')?.query, 'b');
    });

    test('tags', () {
      final c = context('text #pro‸')!;
      expect(c.kind, AutocompleteKind.tag);
      expect(c.query, 'pro');
      expect(c.triggerRange, const SourceRange(5, 9));
      expect(context('#area/sub‸')?.query, 'area/sub');
      expect(context('a #‸')?.query, '');
      expect(context('#‸'), isNull, reason: 'probably a heading');
      expect(context('issue #12‸'), isNull, reason: "numbers aren't tags");
      expect(context('a#b‸'), isNull, reason: 'not at a word boundary');
      expect(context('- [ ] task #to‸')?.query, 'to');
      expect(context('#über‸')?.query, 'über');
    });

    test('slash', () {
      final c = context('/hea‸')!;
      expect(c.kind, AutocompleteKind.slash);
      expect(c.query, 'hea');
      expect(context('text /‸')?.query, '');
      expect(context('- /ta‸')?.kind, AutocompleteKind.slash);
      expect(context('> /co‸')?.kind, AutocompleteKind.slash);
      expect(context('http://x‸'), isNull);
      expect(context('and/or‸'), isNull);
      expect(context('/a b‸'), isNull);
    });

    test('nothing in code, math, comments or frontmatter', () {
      expect(context('`[[x‸`'), isNull);
      expect(context('```\n#tag‸\n```'), isNull);
      expect(context(r'$x #y‸$'), isNull);
      expect(context('%% #a‸ %%'), isNull);
      expect(context('---\ntags: #a‸\n---'), isNull);
    });

    String? suggest(String marked, String insert, {bool keepOpen = false}) {
      final (text, sel) = parseMarked(marked);
      final ctx = engine.autocomplete(text, sel.start)!;
      final r = engine.apply(ApplySuggestion(ctx, insert, keepOpen: keepOpen), text, sel)!;
      return renderMarked(r.applyTo(text), r.selection);
    }

    test('apply a link suggestion', () {
      expect(suggest('see [[Pro‸', 'Projects/Duo'), 'see [[Projects/Duo]]‸');
    });

    test('apply a link suggestion before an existing close', () {
      expect(suggest('[[Pr‸]] x', 'Projects'), '[[Projects]]‸ x');
      expect(suggest('[[Pr‸]] x', 'Projects#', keepOpen: true), '[[Projects#‸]] x');
    });

    test('apply a tag suggestion', () {
      expect(suggest('a #pr‸', 'project/ios'), 'a #project/ios ‸');
    });
  });

  group('embed insertion', () {
    (String, int) embed(String text, int offset) {
      final r = engine.insertEmbed('d.svg', offset, text);
      return (r.applyTo(text), r.selection.start);
    }

    test('empty note', () => expect(embed('', 0), ('![[d.svg]]\n\n', 12)));
    test('after a text line', () => expect(embed('Hello', 5).$1, 'Hello\n\n![[d.svg]]\n\n'));
    test('between paragraph lines', () => expect(embed('A\nB', 1).$1, 'A\n\n![[d.svg]]\n\nB'));
    test('mid-line moves to the line end', () {
      expect(embed('Hello world\nNext', 3).$1, 'Hello world\n\n![[d.svg]]\n\nNext');
    });
    test('the caret goes past the blank line, even one the note had', () {
      expect(embed('Hi\n', 1), ('Hi\n\n![[d.svg]]\n\n', 16));
      expect(embed('A\n\nB', 1), ('A\n\n![[d.svg]]\n\nB', 15));
    });
    test('already separated', () => expect(embed('A\n\n\n\nB', 3).$1, 'A\n\n![[d.svg]]\n\nB'));
    test('lands as a line of its own', () {
      final (text, _) = embed('Intro text\nmore', 4);
      final line = splitBlocks(text).firstWhere((b) => b.content.startsWith('![['));
      expect(line.content, '![[d.svg]]');
    });
  });
}
