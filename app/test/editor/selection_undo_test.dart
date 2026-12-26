// Block selection and undo in the editor (internal EDITOR §4 and §5): the block actions' "Select
// Block", Copy and delete on it keep the editor invariant; ⌘Z, ⇧⌘Z and the system's undo (iOS
// shake, three-finger swipe) restore the text and the caret.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show CustomScrollView;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/text_sel.dart';

import 'support.dart';

/// The editor invariant: the text is the concatenation of the block sources.
void expectInvariant(EditorDoc doc) => expect(doc.blocks.map((b) => b.block.source).join(), doc.text);

void main() {
  editorTest('⌘Z and ⇧⌘Z undo and redo a typing group, text and caret', 'hello\n', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 5);
    await typeKeys(t, e, ' world');
    // A jump of the caret ends the typing group.
    e.select(const TextSel.collapsed(0));
    e.select(const TextSel.collapsed(11));
    await typeKeys(t, e, '!');
    expect(e.doc.text, 'hello world!\n');

    await chord(t, LogicalKeyboardKey.keyZ);
    expect(e.doc.text, 'hello world\n');
    expect(e.doc.selection, const TextSel.collapsed(11));
    await chord(t, LogicalKeyboardKey.keyZ);
    expect(e.doc.text, 'hello\n');
    expect(e.doc.selection, const TextSel.collapsed(5));
    expect(keyboard(e).text, 'hello\n', reason: 'the keyboard follows');

    await chord(t, LogicalKeyboardKey.keyZ, shift: true);
    expect(e.doc.text, 'hello world\n');
    expect(e.doc.selection, const TextSel.collapsed(11));
    expectInvariant(e.doc);
    await t.pump(h.document.saveDelay * 2);
    expect(await h.file(), 'hello world\n', reason: 'an undo or redo is saved like an edit');
  }, platform: TargetPlatform.macOS);

  editorTest('the system undo (shake, three fingers) reaches the note while focused', 'ab\n', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 2);
    await typeKeys(t, e, 'c');
    final client = UndoManager.client!;
    expect(client.canUndo, isTrue);
    client.handlePlatformUndo(UndoDirection.undo);
    await t.pump();
    expect(e.doc.text, 'ab\n');
    expect(e.doc.selection, const TextSel.collapsed(2));
    expect(client.canRedo, isTrue);
    client.handlePlatformUndo(UndoDirection.redo);
    await t.pump();
    expect(e.doc.text, 'abc\n');
  });

  const note = 'first para\n\n- item one\n- item two\n\nlast\n';
  editorTest('Select Block, Copy and delete keep the invariant; undo brings the block back', note, (
    t,
    h,
  ) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    final e = h.editor;
    await caretAt(t, e, note.indexOf('one'));
    final at = t.getCenter(find.text('item one', findRichText: true));
    await t.tapAt(at, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Select Block'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    final block = TextSel(note.indexOf('- item one'), note.indexOf('\n- item two'));
    expect(e.doc.selection, block);

    await chord(t, LogicalKeyboardKey.keyC);
    expect(copied, '- item one', reason: 'Copy gives the Markdown source');

    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    await t.pump();
    expect(e.doc.text, note.replaceRange(block.start, block.end, ''));
    expectInvariant(e.doc);

    await chord(t, LogicalKeyboardKey.keyZ);
    expect(e.doc.text, note);
    expect(e.doc.selection, block);
    expectInvariant(e.doc);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
  }, platform: TargetPlatform.macOS);

  final long = List.generate(400, (i) => i.isEven ? '- item $i' : 'line $i').join('\n');
  editorTest('⌘A then scrolling keeps the whole note selected', long, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 3);
    await chord(t, LogicalKeyboardKey.keyA);
    expect(e.doc.selection, TextSel(0, long.length));
    for (var i = 0; i < 3; i++) {
      await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await t.pump();
    }
    expect(h.scroll.offset, greaterThan(0));
    expect(e.doc.selection, TextSel(0, long.length));
    expect(t.takeException(), isNull);
  }, platform: TargetPlatform.macOS);

  editorTest('typed tasks survive ⌘A, then undo all the way and redo all the way', 'old\n', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 1);
    await chord(t, LogicalKeyboardKey.keyA);
    // The keyboard replaces the selection with the first key.
    final v = keyboard(e);
    await send(
      t,
      e,
      TextEditingDeltaReplacement(
        oldText: v.text,
        replacementText: '-',
        replacedRange: TextRange(start: v.selection.start, end: v.selection.end),
        selection: TextSelection.collapsed(offset: v.selection.start + 1),
        composing: TextRange.empty,
      ),
    );
    await typeKeys(t, e, ' [ ] first task\nsecond task\nthird');
    const typed = '- [ ] first task\n- [ ] second task\n- [ ] third';
    expect(e.doc.text, typed, reason: 'tasks continue on Return');
    await chord(t, LogicalKeyboardKey.keyA);
    expect(e.doc.text, typed, reason: '⌘ with a selection changes nothing');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    var undos = 0;
    while (e.doc.text != 'old\n' && undos < 20) {
      await chord(t, LogicalKeyboardKey.keyZ);
      undos++;
    }
    expect(e.doc.text, 'old\n');
    for (var i = 0; i < undos; i++) {
      await chord(t, LogicalKeyboardKey.keyZ, shift: true);
      expectInvariant(e.doc);
    }
    expect(e.doc.text, typed, reason: 'undo then redo comes back to the same text');
  }, platform: TargetPlatform.macOS);
}
