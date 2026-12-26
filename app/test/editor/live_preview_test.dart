// Rendered blocks with the caret in them (internal EDITOR §6: the caret moved weirdly into a
// diagram from below, and a formula vanished while edited): a formula, a diagram and an embed
// are drawn under their source while it is edited, so a block never shrinks when the caret
// comes in (the floating cursor went in and out of a diagram at every step).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/embed_view.dart';
import 'package:note_duo/renderers/mermaid_look.dart';
import 'package:note_duo/renderers/mermaid_renderer.dart';
import 'package:note_duo/renderers/mermaid_view.dart';

import 'support.dart';

const diagram = 'Top line\n\n```mermaid\ngraph TD\n  A --> B\n  B --> C\n```\n\nBelow one\nBelow two\n';

/// A diagram as a picture taller than its source, kept once drawn (as the real renderer's
/// cache); `bad` fails. Counts what it draws.
final class TallMermaid implements MermaidRenderer {
  final drawn = <String>[];
  final _cache = <String, MermaidImage>{};

  @override
  MermaidImage? cached(String source, {required MermaidLook look, required double scale}) => _cache[source];

  @override
  Future<MermaidImage> render(String source, {required MermaidLook look, required double scale}) async {
    drawn.add(source);
    if (source.contains('bad')) throw const MermaidError('Parse error');
    return _cache[source] = MermaidImage(png, 200, 300, 1);
  }
}

Finder richText(String text) => find.text(text, findRichText: true);

String lineAt(String text, int offset) => text.substring(text.lastIndexOf('\n', offset - 1) + 1, offset);

void main() {
  final mermaid = TallMermaid();

  editorTest(
    'a diagram stays under its source with the caret in it, drawn again a moment after typing',
    diagram,
    overrides: [mermaidRendererProvider.overrideWithValue(mermaid)],
    (t, h) async {
      await t.pump();
      final picture = find.byType(Image);
      expect(picture, findsOneWidget);
      final e = h.editor;
      await caretAt(t, e, diagram.indexOf('  B --> C') + 9);
      await t.pump();
      expect(richText('```mermaid\ngraph TD\n  A --> B\n  B --> C\n```'), findsOneWidget);
      expect(picture, findsOneWidget, reason: 'the diagram under its source');
      final source = t.getRect(richText('```mermaid\ngraph TD\n  A --> B\n  B --> C\n```'));
      expect(t.getRect(picture).top, greaterThan(source.bottom));

      final before = mermaid.drawn.length;
      await typeKeys(t, e, '\n  C --> D');
      await t.pump();
      expect(picture, findsOneWidget, reason: 'the last picture stays while typing');
      expect(mermaid.drawn.length, before, reason: 'not drawn at each key');
      await t.pump(MermaidView.settle);
      await t.pump();
      expect(mermaid.drawn.last, contains('C --> D'));

      await typeKeys(t, e, ' bad');
      await t.pump(MermaidView.settle);
      await t.pump();
      expect(find.text('Parse error'), findsOneWidget);
      expect(picture, findsOneWidget, reason: 'the last picture, faint');
      expect(
        t.widget<Opacity>(find.ancestor(of: picture, matching: find.byType(Opacity))).opacity,
        lessThan(1),
      );
    },
  );

  editorTest(
    'the floating cursor goes up through a diagram steadily (it flipped in and out of it)',
    diagram,
    overrides: [mermaidRendererProvider.overrideWithValue(TallMermaid())],
    (t, h) async {
      final e = h.editor;
      await caretAt(t, e, diagram.indexOf('Below two') + 3);
      await t.pump();
      e.floatingCursor(RawFloatingCursorPoint(state: FloatingCursorDragState.Start));
      await t.pump();
      final heads = <int>[];
      for (var dy = 0.0; dy > -500; dy -= 6) {
        e.floatingCursor(
          RawFloatingCursorPoint(offset: Offset(0, dy), state: FloatingCursorDragState.Update),
        );
        await t.pump();
        await t.pump();
        heads.add(e.doc.selection.head);
      }
      e.floatingCursor(RawFloatingCursorPoint(state: FloatingCursorDragState.End));
      await t.pump(const Duration(milliseconds: 400));
      for (var i = 1; i < heads.length; i++) {
        expect(heads[i], lessThanOrEqualTo(heads[i - 1]), reason: 'step $i of $heads');
      }
      final lines = {for (final o in heads) lineAt(diagram, o)};
      expect(lines, containsAll(['```', '  B', '  A', 'gra']), reason: 'line by line through the source');
      expect(heads.last, lessThan(diagram.indexOf('```mermaid')));
    },
  );

  editorTest(
    '↑ and ↓ step over the diagram under the source, line by line',
    diagram,
    overrides: [mermaidRendererProvider.overrideWithValue(TallMermaid())],
    (t, h) async {
      final e = h.editor;
      final close = diagram.lastIndexOf('```');
      await caretAt(t, e, diagram.indexOf('Below one'));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pump();
      expect(e.doc.selection.head, close + 3, reason: 'the blank line, then the closing fence (its end)');
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(
        e.doc.selection.head,
        close + 4,
        reason: 'past the diagram: the line under the block, not the note’s end',
      );
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(e.doc.selection.head, diagram.indexOf('Below one'));
    },
  );

  const math = 'Intro\n\n\$\$\n\\frac{1}{2}\n\$\$\n\nAfter\n';
  editorTest('a formula is drawn under its source; a broken one shows the parser’s message', math, (
    t,
    h,
  ) async {
    expect(find.byType(Math), findsOneWidget);
    final e = h.editor;
    await caretAt(t, e, math.indexOf('{2}') + 2);
    expect(richText('\$\$\n\\frac{1}{2}\n\$\$'), findsOneWidget);
    expect(find.byType(Math), findsOneWidget, reason: 'the formula under its source');
    expect(
      t.getRect(find.byType(Math)).top,
      greaterThan(t.getRect(richText('\$\$\n\\frac{1}{2}\n\$\$')).bottom),
    );
    await send(t, e, backspace(e)); // \frac{1}{} — still parses
    await typeKeys(t, e, '{');
    expect(e.doc.text, contains(r'\frac{1}{{}'));
    expect(find.byType(Math), findsOneWidget);
    expect(find.text(r'\frac{1}{{}'), findsNothing, reason: 'the message, not the source again');
    final close = e.doc.text.lastIndexOf(r'$$');
    e.select(TextSel.collapsed(e.doc.text.indexOf('After')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    expect(e.doc.selection.head, close + 2, reason: 'the blank line, then the closing \$\$ over the formula');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(e.doc.selection.head, close + 3, reason: 'past the formula');
  });

  final links = FakeLinks();
  const embeds = 'Top\n\nPic ![[Duo.png|120]]\n\nAfter\n';
  editorTest('an embed’s card stays under its line with the caret in it', embeds, links: links, (t, h) async {
    await t.pump();
    final card = find.byType(EmbedView);
    expect(card, findsOneWidget);
    await caretAt(t, h.editor, embeds.indexOf('Pic') + 1);
    expect(richText('Pic ![[Duo.png|120]]'), findsOneWidget);
    expect(card, findsOneWidget, reason: 'its card under the source');
    expect(t.getRect(card).top, greaterThan(t.getRect(richText('Pic ![[Duo.png|120]]')).bottom - 1));
    h.editor.select(TextSel.collapsed(embeds.indexOf('After')));
    await t.pump();
    expect(card, findsOneWidget);
    expect(
      richText('Pic ![[Duo.png|120]]'),
      findsNothing,
      reason: 'away from the caret, the line hides its source',
    );
  });
}
