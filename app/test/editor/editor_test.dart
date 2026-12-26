// The editor on the keyboard: one connection, typing, IME composition, Return and Backspace
// across blocks, the caret's motion, the floating cursor and saving.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';

import 'support.dart';

const note = '# Title\n\nSome **bold** text\n- item one\n- [ ] task\n\n```dart\ncode\n```\nend\n';

void main() {
  editorTest('one keyboard connection: tapping other blocks never closes or hides it', note, (t, h) async {
    final e = h.editor;
    await tapText(t, 'Some bold text');
    expect(e.ime.attached, isTrue);
    t.testTextInput.log.clear();
    for (final text in ['item one', 'task', 'end', 'Title']) {
      await tapText(t, text);
    }
    final calls = t.testTextInput.log.map((c) => c.method).toList();
    expect(calls, isNot(contains('TextInput.clearClient')));
    expect(calls, isNot(contains('TextInput.hide')));
    expect(calls, isNot(contains('TextInput.setClient')));
    expect(keyboard(e).text, note, reason: 'a small note: the keyboard has all of it');
  });

  editorTest('typing goes into the note and is saved after a pause', note, (t, h) async {
    final e = h.editor;
    await tapText(t, 'Some bold text');
    e.select(TextSel.collapsed(note.indexOf(' text')));
    await t.pump();
    final syncs = e.ime.setEditingStateCount;
    await typeKeys(t, e, '!!');
    final edited = note.replaceFirst('**bold** text', '**bold**!! text');
    expect(e.doc.text, edited);
    expect(e.ime.setEditingStateCount, syncs, reason: 'a plain change is not echoed back');
    expect(await h.file(), note, reason: 'not saved while typing');
    await t.pump(const Duration(seconds: 1));
    expect(await h.file(), edited);
    expect(h.document.isDirty, isFalse);
  });

  editorTest('Return continues a list and re-syncs the keyboard', note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, note.indexOf('item one') + 'item one'.length);
    await send(t, e, insert(e, '\n'));
    expect(e.doc.text, contains('- item one\n- \n- [ ] task'));
    expect(keyboard(e).text, e.doc.text);
    expect(keyboard(e).selection.baseOffset, e.doc.text.indexOf('- \n- [ ]') + 2);
  });

  editorTest('backspace at a list item start removes the bullet, then joins lines', note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, note.indexOf('item one'));
    expect(keyboard(e).selection.baseOffset, note.indexOf('item one'));
    await send(t, e, backspace(e));
    expect(e.doc.text, contains('Some **bold** text\nitem one\n'));
    await send(t, e, backspace(e));
    expect(e.doc.text, contains('Some **bold** textitem one\n'));
    expect(keyboard(e).text, e.doc.text);
  });

  editorTest('backspace at the start of a code block never breaks the fence', note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, note.indexOf('```dart'));
    await send(t, e, backspace(e));
    expect(e.doc.text, note);
    expect(keyboard(e).text, note, reason: 'the keyboard is put back');
  });

  editorTest('the caret skips line prefixes', note, (t, h) async {
    final e = h.editor;
    e.select(TextSel.collapsed(note.indexOf('- item')));
    expect(e.doc.selection.head, note.indexOf('item one'));
  });

  editorTest('arrow keys cross blocks and keep the goal column', note, (t, h) async {
    final e = h.editor;
    await tapText(t, 'Some bold text');
    e.select(TextSel.collapsed(note.indexOf('Some') + 2));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(e.doc.blockAt(e.doc.selection.head).fieldText, 'item one');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(e.doc.blockAt(e.doc.selection.head).fieldText, 'task');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    expect(e.doc.blockAt(e.doc.selection.head).fieldText, 'Some **bold** text');
    e.select(TextSel.collapsed(note.indexOf('Some')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    expect(e.doc.selection.head, note.indexOf('\n\nSome') + 1, reason: 'to the empty line above');
  });

  editorTest('IME composition is not interrupted by the editor', note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, note.indexOf('end') + 3);
    final syncs = e.ime.setEditingStateCount;
    final v = keyboard(e);
    final at = v.selection.baseOffset;
    await send(
      t,
      e,
      TextEditingDeltaInsertion(
        oldText: v.text,
        textInserted: 'に',
        insertionOffset: at,
        selection: TextSelection.collapsed(offset: at + 1),
        composing: TextRange(start: at, end: at + 1),
      ),
    );
    expect(e.doc.text, endsWith('endに\n'));
    expect(e.ime.setEditingStateCount, syncs);
    final v2 = keyboard(e);
    await send(
      t,
      e,
      TextEditingDeltaReplacement(
        oldText: v2.text,
        replacementText: '日本',
        replacedRange: TextRange(start: at, end: at + 1),
        selection: TextSelection.collapsed(offset: at + 2),
        composing: TextRange.empty,
      ),
    );
    expect(e.doc.text, endsWith('end日本\n'));
  });

  editorTest(
    'a long note: the keyboard gets a window that follows the caret',
    List.generate(3000, (i) => i.isEven ? '- item $i' : 'line **$i**').join('\n'),
    (t, h) async {
      final e = h.editor;
      final text = e.doc.text;
      await tapText(t, 'item 0');
      final v = keyboard(e);
      expect(v.text.length, lessThan(17000));
      expect(text.startsWith(v.text), isTrue);
      final far = text.indexOf('item 2000');
      e.select(TextSel.collapsed(far));
      await t.pump();
      final w = keyboard(e);
      final from = text.indexOf(w.text);
      expect(from, greaterThan(0));
      expect(from + w.selection.baseOffset, far);
      await send(t, e, insert(e, 'X'));
      expect(e.doc.text.substring(far, far + 6), 'Xitem ');
    },
  );

  editorTest('a heading shows its # only on the caret line; Backspace after # removes them', note, (
    t,
    h,
  ) async {
    final e = h.editor;
    expect(find.text('Title', findRichText: true), findsOneWidget);
    await tapText(t, 'Title');
    expect(find.text('# Title', findRichText: true), findsOneWidget);
    await caretAt(t, e, note.indexOf('Title'));
    await send(t, e, backspace(e));
    expect(e.doc.text, startsWith('Title\n'), reason: 'the engine’s smart Backspace (internal EDITOR §3)');
    expect(keyboard(e).text, e.doc.text);
  });

  editorTest('Return inside a heading splits it; backspace at its start joins', 'para\n## Head line\n', (
    t,
    h,
  ) async {
    final e = h.editor;
    await caretAt(t, e, 'para\n## Head'.length);
    await send(t, e, insert(e, '\n'));
    expect(e.doc.text, 'para\n## Head\n line\n');
    await caretAt(t, e, 'para\n'.length);
    await send(t, e, backspace(e));
    expect(e.doc.text, 'para## Head\n line\n');
  });

  editorTest('spacebar trackpad: a floating caret follows, the real caret snaps to text', note, (t, h) async {
    final e = h.editor;
    await tapText(t, 'Some bold text');
    final start = e.doc.selection.head;
    e.ime.updateFloatingCursor(RawFloatingCursorPoint(state: FloatingCursorDragState.Start));
    await t.pump();
    e.ime.updateFloatingCursor(
      RawFloatingCursorPoint(state: FloatingCursorDragState.Update, offset: const Offset(0, 30)),
    );
    await t.pump();
    expect(find.byType(AnimatedPositioned), findsOneWidget, reason: 'the floating caret');
    expect(e.doc.blockAt(e.doc.selection.head).fieldText, 'item one');
    expect(e.doc.selection.head, isNot(start));
    e.ime.updateFloatingCursor(RawFloatingCursorPoint(state: FloatingCursorDragState.End));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.byType(AnimatedPositioned), findsNothing);
  });

  editorTest(
    'holding the trackpad at the bottom edge scrolls at a bounded speed',
    List.generate(600, (i) => 'line $i').join('\n'),
    (t, h) async {
      final e = h.editor;
      await tapText(t, 'line 3');
      e.ime.updateFloatingCursor(RawFloatingCursorPoint(state: FloatingCursorDragState.Start));
      await t.pump();
      e.ime.updateFloatingCursor(
        RawFloatingCursorPoint(state: FloatingCursorDragState.Update, offset: const Offset(0, 5000)),
      );
      var last = h.scroll.offset;
      var maxStep = 0.0;
      for (var frame = 0; frame < 60; frame++) {
        await t.pump(const Duration(milliseconds: 16));
        maxStep = maxStep > h.scroll.offset - last ? maxStep : h.scroll.offset - last;
        last = h.scroll.offset;
      }
      expect(h.scroll.offset, greaterThan(300), reason: 'it scrolls while held at the edge');
      expect(maxStep, lessThan(20), reason: 'about 900 px/s, never a jump');
      final before = h.scroll.offset;
      e.ime.updateFloatingCursor(RawFloatingCursorPoint(state: FloatingCursorDragState.End));
      await t.pump(const Duration(milliseconds: 200));
      expect(h.scroll.offset, before, reason: 'stops when the finger lifts');
      expect(e.doc.blockAt(e.doc.selection.head).fieldText, isNot('line 3'));
    },
  );

  editorTest('read-only: no keyboard and no caret; the text never changes', note, readOnly: true, (
    t,
    h,
  ) async {
    final e = h.editor;
    await tapText(t, 'Some bold text');
    expect(e.ime.attached, isFalse);
    expect(e.keyboardChange(0, 0, 'x', const TextSel.collapsed(1), composing: false), isTrue);
    expect(e.doc.text, note);
    await t.pump(const Duration(seconds: 1));
    expect(await h.file(), note);
  });
}
