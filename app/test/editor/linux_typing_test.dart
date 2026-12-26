// Typing in a note on Linux: the keyboard sends its whole text (its deltas can be wrong), and the
// keys pressed while an input method composes are the input method's.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/model/whole_text_change.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/platform/composing_keys.dart';

import 'support.dart';

/// `|` is the caret, `[…]` what is being composed, `<…>` the selection.
TextEditingValue value(String marked) {
  final text = marked.replaceAll(RegExp(r'[|\[\]<>]'), '');
  int at(String mark) {
    final i = marked.indexOf(mark);
    return i < 0 ? -1 : marked.substring(0, i).replaceAll(RegExp(r'[|\[\]<>]'), '').length;
  }

  final caret = at('|');
  return TextEditingValue(
    text: text,
    selection: caret >= 0
        ? TextSelection.collapsed(offset: caret)
        : TextSelection(baseOffset: at('<'), extentOffset: at('>')),
    composing: at('[') < 0 ? TextRange.empty : TextRange(start: at('['), end: at(']')),
  );
}

/// What the Linux keyboard sends: its whole text, as the note stands then.
Future<void> say(WidgetTester t, NoteEditorState e, String marked) async {
  e.ime.updateEditingValue(value(marked));
  await t.pump();
}

void main() {
  group('the change between two texts', () {
    void change(String from, String to, (int, int, String) expected) => test('$from → $to', () {
      final (:range, :text) = wholeTextChange(value(from), value(to));
      expect((range.start, range.end, text), expected);
    });

    change('**|**', '***|**', (2, 2, '*')); // a star among stars is where the caret was
    change('aa|', 'aaa|', (2, 2, 'a'));
    change('a <word> b', 'a word| b', (2, 6, 'word')); // typed over itself
    change('<one> two', 'o| two', (0, 3, 'o'));
    change('<one> two', '[ｎ|] two', (0, 3, 'ｎ')); // composed over a selection
    change('a [に|] b', 'a [にほ|] b', (2, 3, 'にほ'));
    change('a [にほ|] b', 'a 日本| b', (2, 4, '日本'));
    change('tieng| x', 'ti| x', (2, 5, '')); // an input method deletes around the caret
    change('aaaa|', 'aa|', (2, 4, ''));
    change('a😀|', 'a😀b|', (3, 3, 'b'));
  });

  group('a note', () {
    void linux(String what, String text, Future<void> Function(WidgetTester t, EditorHarness h) body) =>
        editorTest(what, text, body, platform: TargetPlatform.linux);

    linux('asks for whole texts, not deltas', 'A line', (t, h) async {
      await caretAt(t, h.editor, 0);
      final client = t.testTextInput.log.lastWhere((c) => c.method == 'TextInput.setClient');
      expect(((client.arguments as List)[1] as Map)['enableDeltaModel'], isFalse);
    });

    linux('typed letters, Return’s and pairs’ rules', '- one', (t, h) async {
      await caretAt(t, h.editor, 5);
      await say(t, h.editor, '- one!|');
      await say(t, h.editor, '- one!\n|');
      expect(h.document.doc.text, '- one!\n- ', reason: 'the list goes on');
      expect(keyboard(h.editor).text, '- one!\n- ', reason: 'and the keyboard knows');
      await say(t, h.editor, '- one!\n- (|');
      expect(h.document.doc.text, '- one!\n- ()');
    });

    linux('a word composed over a selection, then changed', 'one two', (t, h) async {
      await caretAt(t, h.editor, 0);
      h.editor.select(const TextSel(0, 3));
      await t.pump();
      await say(t, h.editor, '[に|] two');
      await say(t, h.editor, '[にほん|] two');
      await say(t, h.editor, '日本| two');
      await say(t, h.editor, '日本| two');
      expect(h.document.doc.text, '日本 two');
      expect(h.document.doc.selection, const TextSel.collapsed(2));
    });

    linux('a dead key beside a pair leaves the pair alone', '``', (t, h) async {
      await caretAt(t, h.editor, 1);
      await say(t, h.editor, '`[`|]`');
      await say(t, h.editor, '`|`'); // taken back before the letter comes
      expect(h.document.doc.text, '``');
      await say(t, h.editor, '`è|`');
      expect(h.document.doc.text, '`è`');
    });

    linux('while composing, the keys are the input method’s', 'one\ntwo', (t, h) async {
      await caretAt(t, h.editor, 7);
      await say(t, h.editor, 'one\ntwo[に|]');
      for (final key in [
        LogicalKeyboardKey.backspace,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.escape,
      ]) {
        expect(await t.sendKeyEvent(key), isFalse, reason: 'left to the input method');
      }
      expect(h.document.doc.text, 'one\ntwoに');
      expect(h.document.doc.selection, const TextSel.collapsed(8));
      await say(t, h.editor, 'one\ntwo二|');
      expect(await t.sendKeyEvent(LogicalKeyboardKey.backspace), isTrue);
      expect(h.document.doc.text, 'one\ntwo');
    });
  });

  testWidgets('a text field’s keys too, while it composes', (t) async {
    // ignore: deprecated_member_use
    final keys = ServicesBinding.instance.keyEventManager;
    // ignore: deprecated_member_use
    final before = keys.keyMessageHandler;
    leaveComposingKeys();
    final text = TextEditingController(text: 'one'), focus = FocusNode();
    addTearDown(text.dispose);
    addTearDown(focus.dispose);
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        builder: (_, _) => EditableText(
          controller: text,
          focusNode: focus,
          style: const TextStyle(),
          cursorColor: const Color(0xFF000000),
          backgroundCursorColor: const Color(0xFF000000),
        ),
      ),
    );
    await t.showKeyboard(find.byType(EditableText));
    t.testTextInput.updateEditingValue(value('one[に|]'));
    await t.pump();
    expect(await t.sendKeyEvent(LogicalKeyboardKey.backspace), isFalse);
    expect(text.text, 'oneに');
    t.testTextInput.updateEditingValue(value('one二|'));
    await t.pump();
    expect(await t.sendKeyEvent(LogicalKeyboardKey.backspace), isTrue);
    expect(text.text, 'one');
    // ignore: deprecated_member_use
    keys.keyMessageHandler = before;
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
