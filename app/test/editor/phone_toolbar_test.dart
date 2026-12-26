// A phone's editing toolbar: one pill floating over the keyboard; a door opens its own row in the same
// place, ‹ back; Insert the panel in the keyboard's place (insert_panel_test.dart).
// Mock notes only.
import 'dart:ui' show Tristate;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';

import '../layout_rules.dart';
import 'support.dart';

const note = 'Intro word\n\nNext\n';
final pill = find.byType(PhoneToolbar);

Finder button(String label) => find.byKey(ValueKey('toolbar $label'));

ToolbarNamedButton named(WidgetTester t, String label) => t.widget(button(label));

Future<void> phone(WidgetTester t, {double width = 393, double keyboard = 336}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 852)
    ..viewInsets = FakeViewPadding(bottom: keyboard)
    ..padding = FakeViewPadding(bottom: keyboard > 0 ? 0 : 34)
    ..viewPadding = const FakeViewPadding(bottom: 34);
  addTearDown(t.view.reset);
  await t.pump();
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> press(WidgetTester t, String label) async {
  await t.tap(button(label));
  await settle(t);
}

void main() {
  editorTest('the pill floats over the keyboard, only while the note is edited', note, (t, h) async {
    await phone(t);
    expect(pill, findsNothing);
    expect(find.byType(NoteStrip), findsNothing);
    await caretAt(t, h.editor, 3);
    await settle(t);
    Rect at() => t.getRect(find.byType(ToolbarPill));
    expect(at().bottom, lessThan(852 - 336));
    expect(at().center.dx, closeTo(393 / 2, 1));
    for (final label in ['Heading', 'List', 'Style', 'Insert', 'Undo', 'Hide keyboard']) {
      expectHittable(t, button(label));
      expect(button(label).hitTestable(), findsOneWidget, reason: label);
    }
    await phone(t, keyboard: 0); // a hardware keyboard
    await settle(t);
    expect(at().bottom, lessThanOrEqualTo(852 - 34), reason: 'over the home indicator');
    await press(t, 'Hide keyboard');
    expect(h.editor.hasFocus, isFalse);
    expect(pill, findsNothing);
  });

  editorTest('a door opens its row in the same place, which stays for more; ‹ goes back', note, (t, h) async {
    await phone(t);
    await caretAt(t, h.editor, 7);
    await settle(t);
    final at = t.getRect(find.byType(ToolbarPill));
    h.editor.select(const TextSel(6, 10));
    await press(t, 'Style');
    expect(button('Heading'), findsNothing);
    expect(t.getRect(find.byType(ToolbarPill)), at);
    await press(t, 'Bold');
    expect(h.editor.doc.text, startsWith('Intro **word**\n'));
    expect(h.editor.hasFocus, isTrue, reason: 'the keyboard stays');
    expect(named(t, 'Bold').lit, isTrue);
    await press(t, 'Italic');
    expect(h.editor.doc.text, startsWith('Intro ***word***\n'), reason: 'the row stays');
    await press(t, 'Back');
    expect(button('Bold'), findsNothing);
    expect(button('Heading').hitTestable(), findsOneWidget);
  });

  editorTest('the rows morph: both for a moment, then only the new one', note, (t, h) async {
    await phone(t);
    await caretAt(t, h.editor, 3);
    await settle(t);
    await t.tap(button('List'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(button('Task'), findsOneWidget);
    expect(button('Style'), findsOneWidget, reason: 'still going out');
    expect(button('Style').hitTestable(), findsNothing, reason: 'a row on its way out takes no taps');
    await t.pump(const Duration(milliseconds: 600));
    expect(button('Style'), findsNothing);
  });

  editorTest('headings and lists; typing leaves the row open', note, (t, h) async {
    await phone(t);
    await caretAt(t, h.editor, note.indexOf('Next') + 4);
    await settle(t);
    await press(t, 'Heading');
    await press(t, 'Heading 2');
    expect(h.editor.doc.text, endsWith('## Next\n'));
    expect(named(t, 'Heading 2').lit, isTrue);
    await press(t, 'Back');
    await press(t, 'List');
    await press(t, 'Bullets');
    expect(h.editor.doc.text, contains('- Next'));
    expect(named(t, 'Bullets').lit, isTrue);
    await typeKeys(t, h.editor, 'x');
    await settle(t);
    expect(button('Task').hitTestable(), findsOneWidget);
  });

  editorTest(
    'every button of the rows is in reach on a small phone too: a long one slides, ‹ and ✕ stay',
    '$note\n| A | B |\n| - | - |\n| 1 | 2 |\n',
    (t, h) async {
      Future<void> reach(Finder it, String reason) async {
        await t.ensureVisible(it);
        await t.pump();
        expect(it.hitTestable(), findsOneWidget, reason: reason);
        expectHittable(t, it);
      }

      for (final width in [393.0, 320.0]) {
        await phone(t, width: width);
        await caretAt(t, h.editor, 3);
        await settle(t);
        for (final (door, labels) in [
          ('Heading', ['Text', for (var i = 1; i <= 6; i++) 'Heading $i']),
          ('List', ['Bullets', 'Numbers', 'Task', 'Quote', 'Outdent', 'Indent']),
          ('Style', ['Bold', 'Italic', 'Strike', 'Highlight', 'Code', 'Link']),
        ]) {
          await press(t, door);
          for (final label in labels) {
            await reach(button(label), '$label at $width');
          }
          expect(button('Hide keyboard').hitTestable(), findsOneWidget);
          await press(t, 'Back');
        }
        h.editor.select(TextSel.collapsed(h.editor.doc.text.indexOf('1')));
        await settle(t);
        for (final tool in ['Row', 'Column', 'Align', 'Chart', 'Delete']) {
          await reach(find.byKey(ValueKey('table-tool $tool')), '$tool at $width');
        }
        await press(t, 'Back');
        for (final door in ['Style', 'Insert', 'Table', 'Undo', 'Hide keyboard']) {
          await reach(button(door), '$door at $width');
        }
        expect(named(t, 'Heading').onPress, isNull, reason: 'a cell is no heading');
        expect(t.takeException(), isNull, reason: 'no overflow at $width');
      }
    },
  );

  editorTest('the caret stays over the pill', '${'Line\n\n' * 60}End\n', (t, h) async {
    await phone(t);
    await caretAt(t, h.editor, h.editor.doc.text.length);
    await settle(t);
    double caret() => h.editor.caretRect(h.editor.doc.selection.head)!.bottom;
    expect(caret(), lessThan(t.getRect(find.byType(ToolbarPill)).top));
    await press(t, 'Style');
    expect(caret(), lessThan(t.getRect(find.byType(ToolbarPill)).top));
  });

  editorTest('Escape goes back to the main row, the note still edited', note, (t, h) async {
    await phone(t, keyboard: 0);
    await caretAt(t, h.editor, 3);
    await settle(t);
    await press(t, 'Style');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(button('Bold'), findsNothing);
    expect(h.editor.hasFocus, isTrue);
  });

  editorTest('a lit button says so to VoiceOver; Undo and Redo', note, (t, h) async {
    await phone(t);
    await caretAt(t, h.editor, 7);
    h.editor.select(const TextSel(6, 10));
    await settle(t);
    await press(t, 'Style');
    await press(t, 'Bold');
    expect(
      t
          .getSemantics(find.descendant(of: button('Bold'), matching: find.bySubtype<FTappable>()))
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    await press(t, 'Back');
    expect(button('Redo'), findsNothing);
    await press(t, 'Undo');
    expect(h.editor.doc.text, note);
    await press(t, 'Redo');
    expect(h.editor.doc.text, startsWith('Intro **word**\n'));
  });

  editorTest('in a code block the doors are grey', '```\ncode\n```\n', (t, h) async {
    await phone(t);
    await caretAt(t, h.editor, 5);
    await settle(t);
    for (final label in ['Heading', 'List', 'Style', 'Insert']) {
      expect(named(t, label).onPress, isNull, reason: label);
    }
  });

  editorTest('a read-only note has no toolbar', note, readOnly: true, (t, h) async {
    await phone(t);
    await t.tap(find.byType(NoteEditor));
    await settle(t);
    expect(pill, findsNothing);
  });
}
