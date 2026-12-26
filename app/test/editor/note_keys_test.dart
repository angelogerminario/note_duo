// The editor's keys for headings and highlight, a right click on selected words, and the toolbar
// from the keyboard (⌥F10). Mock notes only.
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show ToolStripButton;
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/editor_actions.dart';
import 'package:note_duo/editor/view/editor_names.dart';
import 'package:note_duo/editor/view/toolbar_menus.dart';

import 'support.dart';

const note = 'one two\n\nthree\n';

Future<void> held(WidgetTester t, List<LogicalKeyboardKey> keys, LogicalKeyboardKey key) async {
  for (final k in keys) {
    await t.sendKeyDownEvent(k);
  }
  await t.sendKeyEvent(key);
  for (final k in keys.reversed) {
    await t.sendKeyUpEvent(k);
  }
  await t.pump();
}

const optionCommand = [LogicalKeyboardKey.altLeft, LogicalKeyboardKey.metaLeft];

Future<void> window(WidgetTester t) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1100, 700);
  addTearDown(t.view.reset);
  await t.pump();
}

void main() {
  editorTest('⌥⌘2 a heading, ⌥⌘0 text again; ⇧⌘M highlights', note, (t, h) async {
    await caretAt(t, h.editor, 2);
    await held(t, optionCommand, LogicalKeyboardKey.digit2);
    expect(h.editor.doc.text, startsWith('## one two'));
    await held(t, optionCommand, LogicalKeyboardKey.digit0);
    expect(h.editor.doc.text, note);
    h.editor.select(const TextSel(0, 3));
    await held(t, const [LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.metaLeft], LogicalKeyboardKey.keyM);
    expect(h.editor.doc.text, startsWith('==one== two'));
    expect(keysOf(EditorName.heading2), '⌥⌘2');
    expect(keysOf(EditorName.highlight), '⇧⌘M');
  }, platform: TargetPlatform.macOS);

  editorTest('on Windows Ctrl+Alt and a digit stays the keyboard’s', note, (t, h) async {
    expect(keysOf(EditorName.heading2), isNull);
    expect(editorKeys.keys.whereType<SingleActivator>().where((k) => k.control && k.alt), isEmpty);
  }, platform: TargetPlatform.windows);

  editorTest('a right click on selected words: Copy, Cut, Style; then the block’s', note, (t, h) async {
    await window(t);
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await caretAt(t, h.editor, 2);
    h.editor.select(const TextSel(0, 3));
    await t.pump();
    final word = h.editor.caretRect(1)!.center;
    Future<void> open() async {
      await t.tapAt(word, buttons: kSecondaryButton);
      await t.pumpAndSettle();
    }

    await open();
    expect(find.text('Select Block'), findsOneWidget);
    await t.tap(find.text('Copy'));
    await t.pumpAndSettle();
    expect(copied, 'one');
    expect(h.editor.doc.text, note);
    await open();
    await t.tap(find.text('Style').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Highlight'));
    await t.pumpAndSettle();
    expect(h.editor.doc.text, startsWith('==one== two'));
    h.editor.commands.undo();
    h.editor.select(const TextSel(0, 3));
    await t.pump();
    await open();
    await t.tap(find.text('Cut'));
    await t.pumpAndSettle();
    expect(h.editor.doc.text, startsWith(' two'));
    // Without words the block's alone.
    h.editor.select(const TextSel.collapsed(1));
    await t.pump();
    await open();
    expect(find.text('Cut'), findsNothing);
    expect(find.text('Select Block'), findsOneWidget);
  }, platform: TargetPlatform.macOS);

  editorTest('⌥F10: the arrows go over the strip, Return presses, the note keeps the focus', note, (
    t,
    h,
  ) async {
    await window(t);
    await caretAt(t, h.editor, 2);
    h.editor.select(const TextSel(0, 3));
    await t.pump();
    final ring = find.byWidgetPredicate((w) => w is ToolStripButton && w.ringed);
    String at() => t.widget<ToolStripButton>(ring).name;
    Future<void> start() => held(t, const [LogicalKeyboardKey.altLeft], LogicalKeyboardKey.f10);
    await start();
    expect(at(), 'Heading');
    for (final name in ['List', 'Bold']) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(at(), name);
    }
    expect(h.editor.hasFocus, isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(h.editor.doc.text, startsWith('**one** two'));
    expect(ring, findsNothing);
    // Past the first is the last that can be pressed.
    await start();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    expect(at(), 'Undo');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(ring, findsNothing);
    // A door opens its menu.
    await start();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('toolbar Heading 3')), findsOneWidget);
  }, platform: TargetPlatform.macOS);

  editorTest('on Windows Ctrl+Y brings back what Ctrl+Z took', note, (t, h) async {
    const ctrl = [LogicalKeyboardKey.controlLeft];
    await caretAt(t, h.editor, 3);
    await send(t, h.editor, insert(h.editor, '!'));
    expect(h.editor.doc.text, startsWith('one! two'));
    await held(t, ctrl, LogicalKeyboardKey.keyZ);
    expect(h.editor.doc.text, note);
    await held(t, ctrl, LogicalKeyboardKey.keyY);
    expect(h.editor.doc.text, startsWith('one! two'));
  }, platform: TargetPlatform.windows);

  editorTest('on Windows the menu key and Shift+F10 open the menu at the caret', note, (t, h) async {
    await window(t);
    await caretAt(t, h.editor, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await t.pumpAndSettle();
    expect(find.text('Select Block'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Select Block'), findsNothing);
    h.editor.focus();
    await t.pump();
    await held(t, const [LogicalKeyboardKey.shiftLeft], LogicalKeyboardKey.f10);
    await t.pumpAndSettle();
    expect(find.text('Select Block'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
  }, platform: TargetPlatform.windows);

  editorTest('an IME’s first letter replaces the selected words, as Windows tells it', note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 0);
    e.select(const TextSel(0, 3));
    await t.pump();
    final v = keyboard(e);
    final start = v.selection.start;
    await send(
      t,
      e,
      TextEditingDeltaInsertion(
        oldText: v.text,
        textInserted: 'に',
        insertionOffset: start,
        selection: TextSelection.collapsed(offset: start + 1),
        composing: TextRange(start: start, end: start + 1),
      ),
    );
    expect(e.doc.text, 'に two\n\nthree\n');
  }, platform: TargetPlatform.windows);

  for (final (name, text, pasted, after) in [
    ('a note with plain line ends', 'one\n', 'a\r\nb', 'a\nb'),
    ('a note with Windows’ line ends', 'one\r\n', 'a\nb', 'a\r\nb'),
  ]) {
    editorTest('$name keeps them in what is pasted', text, (t, h) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        return call.method == 'Clipboard.getData' ? {'text': pasted} : null;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await caretAt(t, h.editor, 0);
      await held(t, const [LogicalKeyboardKey.controlLeft], LogicalKeyboardKey.keyV);
      await t.pump();
      expect(h.editor.doc.text, '$after$text');
    }, platform: TargetPlatform.windows);
  }
}
