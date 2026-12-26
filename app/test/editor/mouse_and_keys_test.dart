// The mouse and the keyboard in a note as in Flutter's text fields (internal 1762): clicks counted, a
// drag by words, a button held still first; the line one sees, pages, the Mac's ⇧⌘ and an arrow.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';

import 'inline_test.dart' show wordAt;
import 'note_keys_test.dart' show held;
import 'support.dart';

const note = 'one two three four\n\nfive [the docs](https://example.com) six\n';
const mac = TargetPlatform.macOS;
const command = [LogicalKeyboardKey.metaLeft], shift = LogicalKeyboardKey.shiftLeft;

Future<TestGesture> press(WidgetTester t, Offset at) async {
  final g = await t.startGesture(at, kind: PointerDeviceKind.mouse);
  await t.pump();
  return g;
}

Future<void> click(WidgetTester t, Offset at, int times) async {
  for (var i = 0; i < times; i++) {
    await (await press(t, at)).up();
    await t.pump(const Duration(milliseconds: 50));
  }
}

String selected(NoteEditorState e) => e.doc.text.substring(e.doc.selection.start, e.doc.selection.end);

/// The line of the screen the caret is on.
double lineOf(NoteEditorState e) => e.caretRect(e.doc.selection.head)!.center.dy;

void main() {
  editorTest('a click places the caret going down; two take the word, three the paragraph', note, (
    t,
    h,
  ) async {
    final at = wordAt(t, 'two'), e = h.editor;
    final g = await press(t, at);
    expect(e.hasFocus, isTrue);
    expect(e.doc.selection.isCollapsed && e.doc.selection.head >= 4 && e.doc.selection.head <= 7, isTrue);
    await g.up();
    await t.pump(const Duration(milliseconds: 50));
    await click(t, at, 1);
    expect(selected(e), 'two');
    await click(t, at, 1);
    expect(selected(e), 'one two three four');
    await t.pump(const Duration(seconds: 1));
  }, platform: mac);

  editorTest('a double click that drags goes by words, both ways', note, (t, h) async {
    final at = wordAt(t, 'two');
    await click(t, at, 1);
    final g = await press(t, at);
    await g.moveTo(wordAt(t, 'three'));
    await t.pump();
    expect(selected(h.editor), 'two three');
    await g.moveTo(wordAt(t, 'one'));
    await t.pump();
    expect(selected(h.editor), 'one two');
    await g.up();
    await t.pump(const Duration(seconds: 1));
  }, platform: mac);

  editorTest('a button held still, then moved, selects; so does a drag begun on a link', note, (t, h) async {
    final g = await press(t, wordAt(t, 'two'));
    await t.pump(const Duration(seconds: 1));
    await g.moveTo(wordAt(t, 'four'));
    await t.pump();
    expect(selected(h.editor), contains(' three '));
    await g.up();
    await t.pump(const Duration(seconds: 1));
    final link = await press(t, wordAt(t, 'the docs'));
    await link.moveTo(wordAt(t, 'six'));
    await t.pump();
    expect(h.editor.doc.selection.isCollapsed, isFalse);
    await link.up();
    await t.pump(const Duration(seconds: 1));
  }, platform: mac);

  final long = '${'word ' * 60}end\n\nlast line';
  editorTest('⌘← and ⌘→ stay on the line one sees; ⌘⌫ deletes to its start', long, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 150);
    final line = lineOf(e);
    await held(t, command, LogicalKeyboardKey.arrowRight);
    final end = e.doc.selection.head;
    expect((lineOf(e), end > 150, end < 300), (line, true, true));
    await held(t, command, LogicalKeyboardKey.arrowRight);
    expect(e.doc.selection.head, end, reason: 'there already');
    await held(t, command, LogicalKeyboardKey.arrowLeft);
    final start = e.doc.selection.head;
    expect((lineOf(e), start > 0, start < 150), (line, true, true));
    e.select(const TextSel.collapsed(150));
    await held(t, command, LogicalKeyboardKey.backspace);
    expect(e.doc.selection.head, start);
    expect(e.doc.text.length, long.length - (150 - start));
  }, platform: mac);

  editorTest('⇧⌘ and an arrow grow the selection both ways', long, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 150);
    await held(t, [...command, shift], LogicalKeyboardKey.arrowRight);
    final s = e.doc.selection;
    expect((s.start, s.end > 150), (150, true));
    await held(t, [...command, shift], LogicalKeyboardKey.arrowLeft);
    expect((e.doc.selection.start < 150, e.doc.selection.end), (true, s.end));
    await held(t, [...command, shift], LogicalKeyboardKey.arrowDown);
    expect(e.doc.selection.end, long.length);
    await held(t, [...command, shift], LogicalKeyboardKey.arrowUp);
    expect((e.doc.selection.start, e.doc.selection.end), (0, long.length));
  }, platform: mac);

  final pages = [for (var i = 0; i < 120; i++) 'line $i'].join('\n\n');
  editorTest('Page Down takes the caret a page on, to the end at last; back up', pages, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await t.pumpAndSettle();
    final first = e.doc.selection.head;
    expect((first > 20, h.scroll.offset > 100), (true, true));
    for (var i = 0; i < 40; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await t.pump();
      await t.pump();
    }
    expect(e.doc.selection.head, pages.length);
    await t.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await t.pump();
    await t.pump();
    expect(e.doc.selection.head, lessThan(pages.length));
  }, platform: TargetPlatform.windows);

  editorTest('on the Mac Page Down and End move the page, not the caret', pages, (t, h) async {
    await caretAt(t, h.editor, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect((h.editor.doc.selection.head, h.scroll.offset > 100), (2, true));
    await t.sendKeyEvent(LogicalKeyboardKey.end);
    await t.pump();
    await t.pump();
    expect(find.text('line 119', findRichText: true), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pump();
    expect((h.scroll.offset, h.editor.doc.selection.head), (0, 2));
  }, platform: mac);
}
