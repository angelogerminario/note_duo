// The editing toolbar of a wide window: a strip across the note, there while the note can be edited,
// its buttons always the same and where they are. Its doors open menus; Heading and List say what the
// caret is in; in code nothing formats. Mock notes only.
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/note_mode.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/editor_names.dart';
import 'package:note_duo/editor/view/editor_page.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';

import '../layout_rules.dart';
import 'support.dart';

const note = '# Title\n\nA **bold** word\n\n- [ ] task\n\n```dart\nfinal a = 1;\n```\n\nEnd\n';
final strip = find.byType(NoteStrip);

Finder button(String label) => find.byKey(ValueKey('toolbar $label'));

Future<void> window(WidgetTester t, double width, {double height = 700}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height);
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

/// [item] of the menu [door] opens.
Future<void> pick(WidgetTester t, String door, String item) async {
  await press(t, door);
  await t.tap(find.descendant(of: find.byType(MenuScope), matching: button(item)));
  await settle(t);
}

ToolStripButton door(WidgetTester t, String label) => t.widget(button(label));

void main() {
  editorTest('the strip is there before the caret is, and the text stays as it comes and goes', note, (
    t,
    h,
  ) async {
    await window(t, 1100);
    final at = t.getRect(strip), text = t.getRect(find.byType(EditorPage));
    expect(at.width, 1100);
    expect(text.top, closeTo(at.bottom, 0.5), reason: 'the page is under it, not behind it');
    expect(door(t, 'Heading').tinted, isFalse, reason: 'no caret yet: it says nothing');
    final caret = h.editor.blockBounds(h.editor.doc.blocks.last.id);
    await caretAt(t, h.editor, 3);
    await settle(t);
    expect(t.getRect(strip), at);
    h.editor.keyboardClosed();
    await settle(t);
    expect(t.getRect(strip), at);
    expect(h.editor.blockBounds(h.editor.doc.blocks.last.id), caret);
  });

  editorTest('every button can be hit in every width, and none moves with the caret', note, (t, h) async {
    for (final width in [1400.0, 1100.0, 900.0, 720.0]) {
      await window(t, width);
      await caretAt(t, h.editor, note.indexOf('word'));
      await settle(t);
      const doors = ['Heading', 'List', 'Style', 'Insert', 'Undo', 'Hide keyboard'];
      Map<String, Rect> places() => {for (final label in doors) label: t.getRect(button(label))};
      for (final label in doors) {
        expectOnScreen(t, button(label));
        expectHittable(t, button(label));
      }
      final before = places();
      for (final at in ['Title', 'task', 'final', 'End']) {
        h.editor.select(TextSel.collapsed(note.indexOf(at)));
        await t.pump();
        expect(places(), before, reason: '$at at $width');
      }
    }
    expect(t.takeException(), isNull);
  });

  editorTest('the pane resized, its buttons glide to their places', note, (t, h) async {
    await window(t, 1100);
    await caretAt(t, h.editor, note.indexOf('word'));
    await settle(t);
    double insert() => t.getRect(button('Insert')).left;
    final wide = insert();
    await window(t, 720);
    expect(wide - insert(), lessThan(60), reason: 'not there at once');
    await settle(t);
    expect(button('Bold'), findsNothing);
    final slim = insert();
    expect(slim, lessThan(wide - 150));
    await window(t, 1100);
    expect(insert() - slim, lessThan(60));
    await settle(t);
    expect(insert(), wide);
    expect(button('Bold').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  editorTest(
    'a slim pane keeps every door',
    note,
    wrap: (editor) => Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: 300, child: editor),
    ),
    (t, h) async {
      await window(t, 1100);
      await settle(t);
      for (final label in ['Heading', 'List', 'Style', 'Insert', 'Undo']) {
        expect(button(label).hitTestable(), findsOneWidget, reason: label);
      }
      expect(t.takeException(), isNull);
      await pick(t, 'Style', 'Bold');
      expect(h.editor.doc.text, isNot(note));
    },
  );

  editorTest('Heading and List say what the caret is in; their menus change it, the caret kept', note, (
    t,
    h,
  ) async {
    await window(t, 1100);
    await caretAt(t, h.editor, note.indexOf('word'));
    await settle(t);
    expect(door(t, 'Heading').name, 'Heading');
    await pick(t, 'Heading', 'Heading 2');
    expect(h.editor.doc.text, contains('## A **bold** word'));
    expect(h.editor.hasFocus, isTrue);
    expect(door(t, 'Heading').name, 'Heading 2');
    expect(door(t, 'Heading').tinted, isTrue);
    h.editor.select(TextSel.collapsed(h.editor.doc.text.indexOf('task')));
    await t.pump();
    expect(door(t, 'List').name, 'Task');
    await pick(t, 'List', 'Bullets');
    expect(h.editor.doc.text, contains('- task'));
    expect(door(t, 'List').name, 'Bullets');
  }, platform: TargetPlatform.macOS);

  editorTest('Bold is lit in bold, and takes it away; Undo stays where it is as Redo comes', note, (
    t,
    h,
  ) async {
    await window(t, 1100);
    await caretAt(t, h.editor, note.indexOf('bold') + 2);
    await settle(t);
    expect(door(t, 'Bold').lit, isTrue);
    expect(door(t, 'Italic').lit, isFalse);
    await press(t, 'Bold');
    expect(h.editor.doc.text, contains('A bold word'));
    expect(door(t, 'Bold').lit, isFalse);
    expect(button('Redo'), findsNothing);
    final undo = t.getRect(button('Undo'));
    await press(t, 'Undo');
    expect(h.editor.doc.text, note);
    expect(t.getRect(button('Undo')), undo);
    await press(t, 'Redo');
    expect(h.editor.doc.text, contains('A bold word'));
  });

  editorTest('in a code block nothing formats; undo still works', note, (t, h) async {
    await window(t, 1100);
    await caretAt(t, h.editor, note.indexOf('final') + 3);
    await settle(t);
    for (final label in ['Heading', 'List', 'Bold', 'Italic', 'Link', 'Style', 'Insert']) {
      expect(door(t, label).onPress, isNull, reason: label);
    }
    await typeKeys(t, h.editor, 'x');
    expect(door(t, 'Undo').onPress, isNotNull);
  });

  editorTest('pressed before the caret was anywhere: the note is edited at its end', note, (t, h) async {
    await window(t, 1100);
    await pick(t, 'Insert', 'Tag');
    expect(h.editor.doc.text, '$note#');
    expect(h.editor.hasFocus, isTrue);
  });

  editorTest('Insert: a day, a callout, a block', note, (t, h) async {
    await window(t, 1100);
    await caretAt(t, h.editor, note.length);
    await press(t, 'Insert');
    await press(t, 'Callout');
    await press(t, 'Callout: Warning');
    expect(h.editor.doc.text, contains('> [!warning]'));
    h.editor.commands.undo();
    await settle(t);
    await pick(t, 'Insert', 'Divider');
    expect(h.editor.doc.text, contains('---'));
    h.editor.commands.undo();
    await settle(t);
    await press(t, 'Insert');
    await press(t, 'Date');
    await press(t, 'Tomorrow');
    final day = DateTime.now().add(const Duration(days: 1));
    expect(h.editor.doc.text, contains('${day.year}-'));
  });

  editorTest('everything has a place on it: a button, or an item of a door', note, (t, h) async {
    await window(t, 1100);
    await caretAt(t, h.editor, note.length);
    await settle(t);
    final found = <EditorName>{};
    void look() => found.addAll([
      for (final name in EditorName.values)
        if (t.any(button(name.label))) name,
    ]);
    look();
    for (final label in ['Heading', 'List', 'Style', 'Insert']) {
      await press(t, label);
      look();
      await t.tapAt(const Offset(1000, 600));
      await settle(t);
    }
    // Only where there is a vault to write to, a camera, something to redo.
    const needs = {EditorName.camera, EditorName.newCanvas, EditorName.pickCanvas, EditorName.redo};
    expect(EditorName.values.toSet().difference(found), needs);
  });

  editorTest('a pointer over a button shows its keys, and its name where it isn’t written', note, (
    t,
    h,
  ) async {
    await window(t, 1100);
    await caretAt(t, h.editor, 3);
    await settle(t);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    Future<void> over(String label) async {
      await mouse.moveTo(t.getCenter(button(label)));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 300));
    }

    await over('Bold');
    expect(find.text('Bold ⌘B'), findsOneWidget);
    await mouse.moveTo(const Offset(500, 600));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Bold ⌘B'), findsNothing);
  }, platform: TargetPlatform.macOS);

  editorTest('a read-only note has none', note, readOnly: true, (t, h) async {
    await window(t, 1100);
    expect(strip, findsNothing);
  });

  final mode = ValueNotifier(NoteMode.livePreview);
  editorTest(
    'nor has one that is being read, the page the same',
    note,
    wrap: (editor) => ValueListenableBuilder(
      valueListenable: mode,
      builder: (context, mode, _) {
        final NoteEditor(:document, :controller) = editor as NoteEditor;
        return NoteEditor(document: document, controller: controller, mode: mode);
      },
    ),
    (t, h) async {
      await window(t, 1100);
      expect(strip, findsOneWidget);
      final state = h.editor;
      mode.value = NoteMode.reading;
      await t.pump();
      expect(strip, findsNothing);
      expect(h.editor, same(state));
    },
  );
}
