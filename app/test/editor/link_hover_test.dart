// Links and the mouse: a note not written yet looks so (asked for once for the whole note), a line
// and the hand on a link, and a peek at its note after a rest on it.
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

RenderParagraph _line(WidgetTester t, String word) =>
    t.renderObject(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(word)).first);

/// The style [word] is drawn in.
TextStyle _styleOf(WidgetTester t, String word) {
  final p = _line(t, word);
  final at = p.text.toPlainText().indexOf(word);
  TextStyle? found;
  var from = 0;
  void walk(InlineSpan span, TextStyle above) {
    if (span is! TextSpan) {
      from++;
      return;
    }
    final style = above.merge(span.style);
    final length = span.text?.length ?? 0;
    if (at >= from && at < from + length) found = style;
    from += length;
    span.children?.forEach((c) => walk(c, style));
  }

  walk(p.text, const TextStyle());
  return found!;
}

Offset _at(WidgetTester t, String word) {
  final p = _line(t, word);
  final i = p.text.toPlainText().indexOf(word);
  final box = p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + word.length)).first;
  return p.localToGlobal(box.toRect().center);
}

bool _underlined(TextStyle s) => s.decoration?.contains(TextDecoration.underline) ?? false;

void main() {
  const note =
      'To [[Other]] and [[Idea|a new one]]\n\n| [[Idea]] cell |\n| --- |\n| [[Other#Top\\|there]] |\n\nEnd\n';

  final asked = FakeLinks()..gone = const {'Idea', 'Second'};
  editorTest(
    'links to notes not there yet: one question for the note, again when it matters',
    note,
    links: asked,
    (t, h) async {
      await t.pump();
      expect(asked.asked, [
        {'Other', 'Idea'},
      ]);
      final real = _styleOf(t, 'Other'), gone = _styleOf(t, 'a new one');
      expect(gone.decorationStyle, TextDecorationStyle.dashed);
      expect(gone.color, isNot(real.color));
      expect(_underlined(real), isFalse);
      expect(_styleOf(t, 'Idea').decorationStyle, TextDecorationStyle.dashed, reason: 'in a cell too');
      expect(_styleOf(t, 'there').decorationStyle, isNot(TextDecorationStyle.dashed));

      // Typing that adds no link asks nothing; a new link asks, once the typing rests.
      await caretAt(t, h.editor, note.indexOf('End') + 3);
      await typeKeys(t, h.editor, ' ab');
      await t.pump(const Duration(milliseconds: 400));
      expect(asked.asked, hasLength(1));
      await typeKeys(t, h.editor, ' [[Second');
      await t.pump(const Duration(milliseconds: 400));
      expect(asked.asked.last, contains('Second'));

      // The note was made.
      asked.gone = const {};
      asked.change();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(_styleOf(t, 'a new one').decorationStyle, isNot(TextDecorationStyle.dashed));
    },
  );

  final links = FakeLinks()..gone = const {'Idea'};
  editorTest(
    'the mouse on links: the hand, a line, the note after a rest',
    note,
    links: links,
    platform: TargetPlatform.macOS,
    (t, h) async {
      await t.pump();
      final peek = find.byKey(const Key('link-peek'));
      MouseCursor? cursor() => RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await mouse.addPointer(location: _at(t, 'End'));
      addTearDown(mouse.removePointer);
      await t.pump();
      expect(cursor(), SystemMouseCursors.text);

      Future<void> rest() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
      }

      for (final word in ['Other', 'there']) {
        await mouse.moveTo(_at(t, word));
        await t.pump();
        expect(cursor(), SystemMouseCursors.click);
        expect(_underlined(_styleOf(t, word)), isTrue);
        expect(peek, findsNothing, reason: 'not at once');
        await rest();
        expect(peek, findsOneWidget);
        expect(
          find.descendant(of: peek, matching: find.text('Its first line', findRichText: true)),
          findsOneWidget,
        );
        final card = t.getRect(peek);
        expect((Offset.zero & t.view.physicalSize / t.view.devicePixelRatio).contains(card.topLeft), isTrue);
        expect(card.contains(_at(t, word)), isFalse, reason: 'beside its link');
        await mouse.moveTo(_at(t, 'End'));
        await t.pump();
        expect(peek, findsNothing);
        expect(_underlined(_styleOf(t, word)), isFalse);
      }

      // One not there yet has the hand and shows nothing.
      await mouse.moveTo(_at(t, 'a new one'));
      await rest();
      expect(cursor(), SystemMouseCursors.click);
      expect(peek, findsNothing);

      // Typing takes the card away; so does a click, which opens the note.
      await mouse.moveTo(_at(t, 'Other'));
      await rest();
      expect(peek, findsOneWidget);
      await t.tapAt(_at(t, 'Other'), kind: PointerDeviceKind.mouse);
      await t.pump();
      expect(peek, findsNothing);
      expect(links.opened, hasLength(1));
      expect(h.document.doc.text, note);
    },
  );
}
