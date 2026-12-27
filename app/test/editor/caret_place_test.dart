// The caret on an empty line is as high as in a line of text, and where it is once a letter is there:
// right after Return, in every kind of line.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/block_line.dart';

import 'caret_place.dart';
import 'support.dart';

/// Where Return is pressed (`|`).
final _returns = <String, String>{
  'the end of a paragraph': 'Some text|',
  'over a line': 'Some text|\nmore',
  'over an empty line': 'Some text|\n\nmore',
  'the middle of a paragraph': 'Some |text',
  'the start of a paragraph': 'a\n|text',
  'the last empty line': 'a\n\n|',
  'the second under a heading': '# Title\n|',
  'the second under a heading, over text': '# Title\n|\nbody',
  'a picture over text': '![[a.png]]|\nmore',
  'a formula over an empty line':
      r'$$x$$|'
      '\n\nmore',
  'an empty callout line over text': '> [!note] T\n> one\n> |\n\nmore',
  'an empty line between two': 'a\n|\nb',
  for (var i = 1; i <= 6; i++) ...{
    'the end of heading $i': '${'#' * i} Title|',
    'heading $i over its text': '${'#' * i} Title|\nbody',
    'the middle of heading $i': '${'#' * i} Ti|tle',
    'the start of heading $i': 'a\n${'#' * i} |Title',
  },
  'a bullet': '- one|',
  'a bullet between': '- one|\n- two',
  'the middle of a bullet': '- on|e',
  'a number': '1. one|',
  'a number that gets wider': '9. one|',
  'a task': '- [ ] one|',
  'a done task': '- [x] one|',
  'a task between': '- [ ] one|\n- [ ] two',
  'a nested bullet': '- one\n  - two|',
  'a nested number': '1. one\n   1. two|',
  'a nested task': '- [ ] a\n  - [ ] two|',
  'an empty bullet': '- one\n- |',
  'an empty bullet between': '- one\n- |\n- two',
  'an empty nested bullet': '- one\n  - |',
  'an empty task': '- [ ] a\n- [ ] |',
  'an empty number': '1. a\n2. |',
  'text in an item': '- a\n  b|',
  'a quote': '> one|',
  'the middle of a quote': '> one|\n> two',
  'an empty quote line': '> one\n> |',
  'a callout header': '> [!note] T|',
  'a callout': '> [!note] T\n> one|',
  'the middle of a callout': '> [!note] T\n> one|\n> two',
  'an empty callout line': '> [!note] T\n> one\n> |',
  'a list in a quote': '> - one|',
  'a list in a callout': '> [!note] T\n> - one|',
  'the end of code': '```\none|\n```',
  'the middle of code': '```\none|\ntwo\n```',
  'an empty line of code': '```\none\n\n|\n```',
  'an opening fence': '```|',
  'a formula being written': '\$\$\nx|\n\$\$',
  'properties': '---\na: b|\n---\n',
  'a picture': '![[a.png]]|',
  'a formula': r'$$x$$|',
  'a divider': 'a\n\n---|',
  'under a table': '| a |\n| --- |\n| b |\n|',
  'over a heading': 'a|\n# H',
  'over a card': 'a|\n```\nx\n```',
  'bold': 'a **b**|',
  'inline code': 'a `b`|',
  'a tag': 'a #tag|',
  'a link': 'see [[Other]]|',
  'a wrapped line':
      'words that go on and on over the edge of the page so the line has to wrap somewhere, and then more|',
  'a footnote': '[^1]: note|',
  'a trailing space': 'text |',
};

Future<void> _returnThenType(WidgetTester t, EditorHarness h, int at, String name) async {
  final e = h.editor;
  await caretAt(t, e, at);
  await send(t, e, insert(e, '\n'));
  final first = await drawnCaret(t);
  await t.pump(const Duration(milliseconds: 20));
  await t.pump(const Duration(milliseconds: 300));
  expectSameCaret(first, await drawnCaret(t), '$name: the first frame');
  await expectCaretKeepsWithALetter(t, h, name);
}

void main() {
  for (final MapEntry(key: name, value: note) in _returns.entries) {
    final (text, at) = marked(note);
    editorTest('Return: $name', text, (t, h) => _returnThenType(t, h, at, name));
  }

  // One of each kind in larger text.
  for (final name in [
    'over a line',
    'heading 2 over its text',
    'an empty bullet',
    'the middle of a callout',
  ]) {
    final (text, at) = marked(_returns[name]!);
    editorTest(
      'Return in larger text: $name',
      text,
      (t, h) => _returnThenType(t, h, at, name),
      wrap: (editor) => MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6), size: Size(800, 600)),
        child: editor,
      ),
    );
  }

  editorTest('an empty note', '', (t, h) async {
    await caretAt(t, h.editor, 0);
    await expectCaretKeepsWithALetter(t, h, 'the first line');
  });

  const lines = '# Title\n\nText\n\nMore\n> a\n>\n> b\n';
  editorTest('the arrows onto an empty line', lines, (t, h) async {
    final e = h.editor, text = lines.indexOf('Text');
    await caretAt(t, e, text);
    final full = (await drawnCaret(t)).height;
    for (final at in [lines.indexOf('\n\nText') + 1, lines.indexOf('\n\nMore') + 1]) {
      final up = at < text;
      await caretAt(t, e, text);
      await t.sendKeyEvent(up ? LogicalKeyboardKey.arrowUp : LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(e.doc.selection.head, at);
      expect((await drawnCaret(t)).height, moreOrLessEquals(full, epsilon: 0.6));
      // And on to the line past it: the higher caret skips none.
      await t.sendKeyEvent(up ? LogicalKeyboardKey.arrowUp : LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(e.doc.lineAround(e.doc.selection.head).$1, up ? 0 : lines.indexOf('More'));
    }
  });

  editorTest('a Return undone, two lines joined', 'one\ntwo', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 3);
    final before = await drawnCaret(t);
    await send(t, e, insert(e, '\n'));
    e.commands.undo();
    await t.pump();
    expect(e.doc.text, 'one\ntwo');
    expectSameCaret(await drawnCaret(t), before, 'undone');
    await send(t, e, insert(e, '\n'));
    await send(t, e, backspace(e));
    expect(e.doc.text, 'one\ntwo');
    expectSameCaret(await drawnCaret(t), before, 'joined');
  });

  editorTest('a line emptied and written again', 'one\ntwo\nthree', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 7);
    final line = (await drawnCaret(t)).height;
    for (var i = 0; i < 3; i++) {
      await send(t, e, backspace(e));
      expect(
        (await drawnCaret(t)).height,
        moreOrLessEquals(line, epsilon: 0.6),
        reason: '${2 - i} letters left',
      );
    }
    await expectCaretKeepsWithALetter(t, h, 'emptied');
    // What the menus, the arrows and the page's scroll ask for is the same line's.
    expect(e.caretRect(e.doc.selection.head)!.height, moreOrLessEquals(line, epsilon: 0.6));
  });

  editorTest('an empty line being written is a line of text until the caret leaves it', 'a\n\nb', (
    t,
    h,
  ) async {
    final e = h.editor;
    double under() => t.getRect(find.text('b', findRichText: true)).top;
    await caretAt(t, e, 2);
    final empty = under();
    await caretAt(t, e, 0);
    expect(under(), empty, reason: 'the caret moves no line');
    await caretAt(t, e, 2);
    await typeKeys(t, e, 'x');
    final written = under();
    expect(written, greaterThan(empty));
    await send(t, e, backspace(e));
    expect(under(), written, reason: 'emptied, the caret in it');
    await caretAt(t, e, 0);
    expect(under(), empty, reason: 'left');
  });

  // The next line is drawn later, on its callout's own ground: the caret is still seen whole.
  editorTest('nothing covers the caret of an empty line', '> [!note] T\n> one\n>\n> two', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, e.doc.text.indexOf('>\n> two') + 1);
    final caret = await drawnCaret(t);
    final next = t.getRect(find.byType(BlockLine).at(3));
    expect(caret.bottom, greaterThan(next.top), reason: 'it reaches over the next line');
    final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer, scale = t.view.devicePixelRatio;
    final shot = await t.runAsync(() => layer.toImage(Offset.zero & t.view.physicalSize));
    final bytes = (await t.runAsync(() => shot!.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
    int pixel(Offset at) =>
        bytes.getUint32(((at.dy * scale).floor() * shot!.width + (at.dx * scale).floor()) * 4);
    final x = caret.center.dx, middle = pixel(Offset(x, caret.center.dy));
    expect(pixel(Offset(x, caret.top + 3)), middle);
    expect(pixel(Offset(x, caret.bottom - 3)), middle);
    expect(pixel(Offset(x, caret.bottom + 3)), isNot(middle));
    shot!.dispose();
  });
}
