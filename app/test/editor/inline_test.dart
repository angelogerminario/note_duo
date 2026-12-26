// Inline Markdown in the editor: markers hidden away from the caret and dimmed on it,
// the display ↔ source map around them, links opened by a tap (not while edited), their
// long-press menu, and the formatting keys.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/block_display.dart';
import 'package:note_duo/editor/view/display_builder.dart';
import 'package:note_duo/editor/view/editor_styles.dart';
import 'package:note_duo/editor/view/inline_display.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:obsidian_md/obsidian_md.dart';

import 'support.dart';

const note =
    'Intro\n\nSee **bold** and [[Other#Part|the other]] or #project/x.\n\n'
    'Visit [site](https://example.com) now\n';

/// The global centre of [word]'s second character in the line drawing it.
Offset wordAt(WidgetTester t, String word) {
  final rich = find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(word));
  final p = t.renderObject<RenderParagraph>(rich.first);
  final i = p.text.toPlainText().indexOf(word) + 1;
  final box = p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first;
  return p.localToGlobal(box.toRect().center);
}

Finder richText(String text) => find.text(text, findRichText: true);

void main() {
  editorTest('markers are hidden away from the caret and dimmed on it', note, (t, h) async {
    expect(richText('See bold and the other or \u00A0#project/x\u00A0.'), findsOneWidget);
    expect(richText('Visit site now'), findsOneWidget);
    await caretAt(t, h.editor, note.indexOf('See'));
    expect(richText('See **bold** and [[Other#Part|the other]] or \u00A0#project/x\u00A0.'), findsOneWidget);
    expect(richText('Visit site now'), findsOneWidget, reason: 'only the caret’s block shows its source');
  });

  const escapes = '## Title ##\n\nNot \\*emphasis\\*\n';
  editorTest('an escape hides its backslash, a heading its closing #s, away from the caret', escapes, (
    t,
    h,
  ) async {
    expect(richText('Title'), findsOneWidget);
    expect(richText('Not *emphasis*'), findsOneWidget);
    await caretAt(t, h.editor, escapes.indexOf('Not'));
    expect(richText(r'Not \*emphasis\*'), findsOneWidget);
    await caretAt(t, h.editor, escapes.indexOf('Title'));
    expect(richText('## Title ##'), findsOneWidget);
  });

  const entities = 'Fish &amp; chips &copy; 2026\n\nNext\n';
  editorTest(
    'an entity shows its character away from the caret, its source on it (internal 1147)',
    entities,
    (t, h) async {
      expect(richText('Fish & chips © 2026'), findsOneWidget);
      await t.tapAt(wordAt(t, '2026'));
      await t.pump();
      final at = entities.indexOf('2026');
      expect(
        h.editor.doc.selection.head,
        inInclusiveRange(at, at + 4),
        reason: 'a tap past © lands in the source',
      );
      expect(richText('Fish &amp; chips &copy; 2026'), findsOneWidget);
    },
  );

  editorTest(
    'a table cell’s <br> is a line break: hidden, one place; shown, the caret after it on the next '
    'line',
    note,
    (t, h) async {
      final e = EditorStyles.of(t.element(find.byType(NoteEditor)));
      BlockDisplay cell(String text, {required bool active}) {
        final b = DisplayBuilder(text, const TextStyle());
        InlineDisplay(b, e, active: active, breaks: true).draw(parseInline(text), const TextStyle());
        return b.build();
      }

      final hidden = cell('ab<br>cd', active: false);
      expect(hidden.span.toPlainText(), 'ab\ncd');
      expect(hidden.toDisplay(2), 2);
      expect(hidden.toDisplay(6), 3, reason: 'after the tag: the next line');
      expect(hidden.toField(3), 6);

      final shown = cell('ab<br>cd', active: true);
      expect(shown.span.toPlainText(), 'ab\u200B<br>\ncd', reason: 'a place to break before the tag');
      expect(shown.toDisplay(6), 8, reason: 'after the tag: the next line');
      expect(shown.toField(8), 6);
      expect(shown.toField(1), 1);
      expect(cell('a|b', active: false).span.toPlainText(), 'a|b', reason: 'breaks only for <br>');
    },
  );

  editorTest('the display maps onto the source around hidden markers', note, (t, h) async {
    final e = EditorStyles.of(t.element(find.byType(NoteEditor)));
    BlockDisplay display(String text) =>
        blockDisplay(EditorBlock(0, splitBlocks(text).first, 0), const TextStyle(), e, active: false);

    final d = display('a **b** c');
    expect(d.span.toPlainText(), 'a b c');
    expect(d.toField(2), 2, reason: 'before the hidden `**`');
    expect(d.toField(3), 5, reason: 'after b, before its closing `**`');
    expect(d.toDisplay(4), 2);
    expect(d.toDisplay(5), 3);
    expect(d.toDisplay(8), 4);

    final links = display('[[Other#Part|the other]] or #project/x').links;
    expect(links.map((l) => l.target), [
      const WikiLinkTarget(WikiTarget('Other', heading: 'Part', alias: 'the other')),
      const TagLinkTarget('project/x'),
    ]);
    expect(display('<https://a.io> and <me@a.io>').links.map((l) => l.target), [
      const UrlLinkTarget('https://a.io'),
      const UrlLinkTarget('mailto:me@a.io'),
    ]);
    expect(display('Visit www.a.io/x, mail me@a.io.').links.map((l) => l.target), [
      const UrlLinkTarget('http://www.a.io/x'),
      const UrlLinkTarget('mailto:me@a.io'),
    ], reason: 'GFM’s www. and email autolinks (internal 1148)');
  });

  {
    final links = FakeLinks();
    const refs = 'See [the docs][d] now\n\n[d]: https://example.com/docs "Docs"\n';
    editorTest(
      'a reference link shows its text and opens its definition’s URL; the definition stays a line, '
      'its URL a link',
      refs,
      links: links,
      (t, h) async {
        expect(richText('See the docs now'), findsOneWidget);
        expect(richText('[d]: https://example.com/docs "Docs"'), findsOneWidget);
        await t.tapAt(wordAt(t, 'the docs'));
        await t.pump();
        expect(links.opened.single.$1, const UrlLinkTarget('https://example.com/docs'));
        await t.tapAt(wordAt(t, 'example.com'));
        await t.pump();
        expect(links.opened.map((o) => o.$1), [
          const UrlLinkTarget('https://example.com/docs'),
          const UrlLinkTarget('https://example.com/docs'),
        ]);
      },
    );
  }

  {
    final links = FakeLinks();
    const refs = 'See [the docs][d] now\n\n[d]:\n  https://example.com/docs\n  "Docs"\n';
    editorTest(
      'a definition over three lines defines the link; a tap on its URL opens it (internal 1146)',
      refs,
      links: links,
      (t, h) async {
        expect(richText('See the docs now'), findsOneWidget);
        expect(richText('"Docs"'), findsOneWidget, reason: 'its title line, dimmed');
        await t.tapAt(wordAt(t, 'the docs'));
        await t.pump();
        await t.tapAt(wordAt(t, 'example.com'));
        await t.pump();
        expect(
          links.opened.map((o) => o.$1),
          List.filled(2, const UrlLinkTarget('https://example.com/docs')),
        );
      },
    );
  }

  {
    final links = FakeLinks();
    editorTest('a tap on a link opens it', note, links: links, (t, h) async {
      await t.tapAt(wordAt(t, 'the other'));
      await t.pump();
      expect(links.opened.single.$1, isA<WikiLinkTarget>());
      expect((links.opened.single.$1 as WikiLinkTarget).target.heading, 'Part');
      await t.tapAt(wordAt(t, 'site'));
      await t.pump();
      expect(links.opened.last.$1, const UrlLinkTarget('https://example.com'));
    });
  }

  {
    final links = FakeLinks();
    editorTest('a tap on a link the caret is in places the caret', note, links: links, (t, h) async {
      final e = h.editor;
      await caretAt(t, e, note.indexOf('the other'));
      await t.tapAt(wordAt(t, 'Other#Part'));
      await t.pump();
      expect(links.opened, isEmpty);
      expect(e.doc.selection.head, inInclusiveRange(note.indexOf('Other#'), note.indexOf('Other#') + 2));
    });
  }

  {
    final links = FakeLinks();
    editorTest('a long press on a link shows its preview and actions', note, links: links, (t, h) async {
      await t.longPressAt(wordAt(t, 'the other'));
      // The menu measures itself the frame after the press and blooms from the next; its
      // preview comes a frame after it is built.
      await t.pump();
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(richText('Its first line'), findsOneWidget, reason: 'the preview hides markers');
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Open in New Tab'), findsOneWidget);
      expect(find.text('Edit Link'), findsOneWidget);
      expect(find.text('Copy Link'), findsNothing, reason: 'a wikilink has no URL to copy');
      expect(links.opened, isEmpty);
      await t.tap(find.text('Open in New Tab'));
      await t.pump(const Duration(milliseconds: 500));
      expect(links.opened.single.$2, isTrue);
    });
  }

  editorTest('⌘B, ⌘I and ⌘K format the selection', 'Intro word\n', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 0);
    Future<void> chord(LogicalKeyboardKey key) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await t.sendKeyEvent(key);
      await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await t.pump();
    }

    e.select(const TextSel(0, 5));
    await chord(LogicalKeyboardKey.keyB);
    expect(e.doc.text, '**Intro** word\n');
    await chord(LogicalKeyboardKey.keyB);
    expect(e.doc.text, 'Intro word\n');
    e.select(const TextSel(6, 10));
    await chord(LogicalKeyboardKey.keyI);
    expect(e.doc.text, 'Intro *word*\n');
    e.select(const TextSel(0, 5));
    await chord(LogicalKeyboardKey.keyK);
    expect(e.doc.text, startsWith('[Intro]('));
  });
}
