// The table's buttons: on a phone the toolbar's Table page, there by itself in a table, in a wide window
// a bar floating over the table; the same set, one undo step each. Mock notes only.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';

import '../layout_rules.dart';
import 'support.dart';

const table = '| A | B |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |\n';
const note = 'Top\n\n$table\nEnd\n';
final tall =
    'Top\n\n${'More words\n\n' * 6}| A | B |\n| --- | --- |\n${'| 1 | 2 |\n' * 40}\nEnd\n${'\nLast\n' * 30}';

Finder tool(String label) => find.byKey(ValueKey('table-tool $label'));
Finder tab(String title) => find.byKey(ValueKey('toolbar $title'));
Finder cell(String text) => find.text(text, findRichText: true);
Finder inToolbar(Finder f) => find.descendant(of: find.byType(PhoneToolbar), matching: f);

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 600));
}

Future<void> window(WidgetTester t, Size size, {double keyboard = 0}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(t.view.reset);
  await t.pump();
}

/// [item] of the button [label]'s menu; on a phone the Table page first, when another is open.
Future<void> pick(WidgetTester t, String label, String item) async {
  if (!t.any(tool(label))) {
    await t.tap(tab('Table'));
    await settle(t);
  }
  await t.tap(tool(label));
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
  await t.tap(find.text(item));
  await settle(t);
}

/// The buttons at work, wherever they are.
Future<void> works(WidgetTester t, EditorHarness h) async {
  await caretAt(t, h.editor, note.indexOf('1') + 1);
  await settle(t);
  await pick(t, 'Row', 'Insert Row Below');
  expect(h.editor.doc.text, note.replaceFirst('| 1 | 2 |\n', '| 1 | 2 |\n|   |   |\n'));
  expect(h.editor.hasFocus, isTrue, reason: 'the keyboard stays');
  h.editor.commands.undo();
  await settle(t);
  expect(h.editor.doc.text, note, reason: 'one undo step');

  h.editor.select(TextSel.collapsed(note.indexOf('4')));
  await settle(t);
  await pick(t, 'Align', 'Right');
  expect(h.editor.doc.text, note.replaceFirst('| --- | --- |', '| --- | ---: |'));
  h.editor.commands.undo();
  await settle(t);

  h.editor.select(TextSel.collapsed(note.indexOf('4')));
  await settle(t);
  await pick(t, 'Column', 'Move Column Left');
  expect(h.editor.doc.text, contains('| B | A |'));
  h.editor.commands.undo();
  await settle(t);

  h.editor.select(TextSel.collapsed(note.indexOf('4')));
  await settle(t);
  await pick(t, 'Delete', 'Delete Row');
  expect(h.editor.doc.text, note.replaceFirst('| 3 | 4 |\n', ''));
  h.editor.commands.undo();
  await settle(t);
  h.editor.select(TextSel.collapsed(note.indexOf('4')));
  await settle(t);
  await pick(t, 'Delete', 'Delete Table');
  expect(h.editor.doc.text, 'Top\n\n\nEnd\n', reason: 'the table’s source only');
  expect(tool('Row').hitTestable(), findsNothing);
  h.editor.commands.undo();
  await settle(t);
  expect(h.editor.doc.text, note);
}

void main() {
  editorTest('on a phone the caret in a table brings the table’s page, and takes it away', note, (
    t,
    h,
  ) async {
    await window(t, const Size(393, 852), keyboard: 336);
    await caretAt(t, h.editor, note.indexOf('End'));
    await settle(t);
    expect(tool('Row'), findsNothing);
    h.editor.select(TextSel.collapsed(note.indexOf('2')));
    await settle(t);
    for (final label in ['Row', 'Column', 'Align', 'Chart', 'Delete']) {
      expect(inToolbar(tool(label)), findsOneWidget, reason: label);
      expectHittable(t, tool(label));
      expect(tool(label).hitTestable(), findsOneWidget);
    }
    for (final key in ['table-add-row', 'table-add-column', 'table-row-grip', 'table-column-grip']) {
      expectHittable(t, find.byKey(ValueKey(key)));
    }
    // Past the table's border too: the + was cut, and dead, from there on.
    final add = find.byKey(const ValueKey('table-add-column'));
    final at = Offset(t.getRect(find.byType(Table)).right + 6, t.getCenter(add).dy);
    expect(t.hitTestOnBinding(at).path.any((e) => e.target == t.renderObject(add)), isTrue);

    h.editor.select(TextSel.collapsed(note.indexOf('End')));
    await settle(t);
    expect(tool('Row'), findsNothing);
    expect(tab('Insert'), findsOneWidget);
    expect(tab('Table'), findsNothing);

    // ‹ leaves the words' buttons there, the table's one tap away.
    h.editor.select(TextSel.collapsed(note.indexOf('2')));
    await settle(t);
    await t.tap(tab('Back'));
    await settle(t);
    expect(tab('Style').hitTestable(), findsOneWidget);
    await t.tap(tab('Table'));
    await settle(t);
    expect(tool('Row').hitTestable(), findsOneWidget);
  }, platform: TargetPlatform.iOS);

  editorTest('its buttons on a phone', note, (t, h) async {
    await window(t, const Size(393, 852), keyboard: 336);
    await works(t, h);
  }, platform: TargetPlatform.iOS);

  editorTest('its buttons in a wide window', note, (t, h) async {
    await window(t, const Size(1000, 800));
    await works(t, h);
  }, platform: TargetPlatform.macOS);

  editorTest('in a wide window they float over the table, clear of it and of the toolbar', tall, (
    t,
    h,
  ) async {
    await window(t, const Size(1100, 800));
    await caretAt(t, h.editor, tall.indexOf('A |'));
    await settle(t);
    expect(inToolbar(tool('Row')), findsNothing);
    final grid = find.byType(Table);
    expect(tool('Row').hitTestable(), findsOneWidget);
    expect(t.getRect(tool('Row')).bottom, lessThan(t.getRect(grid).top));

    // Scrolled into a table taller than the page: at the page's top, still there to hit.
    h.scroll.jumpTo(h.scroll.offset + 700);
    await t.pump();
    expect(t.getRect(grid).top, lessThan(0));
    expect(t.getRect(tool('Row')).top, greaterThanOrEqualTo(t.getRect(find.byType(NoteStrip)).bottom));
    expect(tool('Row').hitTestable(), findsOneWidget);
    // Past it: gone.
    h.scroll.jumpTo(h.scroll.position.maxScrollExtent);
    await t.pump();
    expect(tool('Row').hitTestable(), findsNothing);
  }, platform: TargetPlatform.macOS);

  editorTest('on an iPad its handles are big enough for a finger, clear of the words', note, (t, h) async {
    await window(t, const Size(1000, 800));
    await caretAt(t, h.editor, note.indexOf('4'));
    await settle(t);
    final grid = t.getRect(find.byType(Table));
    for (final key in ['table-add-row', 'table-add-column', 'table-row-grip', 'table-column-grip']) {
      expectHittable(t, find.byKey(ValueKey(key)));
    }
    final below = find.byKey(const ValueKey('table-add-row'));
    for (final words in ['4', 'End']) {
      final line = t.getRect(cell(words)).deflate(8); // the letters, without the line’s leading
      expect(t.getRect(below).overlaps(line), isFalse, reason: 'not over $words');
    }
    expect(
      t.getRect(find.byKey(const ValueKey('table-add-column'))).center.dx,
      greaterThanOrEqualTo(grid.right),
      reason: 'more of it outside the table than over its words',
    );
    for (final label in ['Row', 'Column', 'Align', 'Chart', 'Delete']) {
      expect(t.getSize(tool(label)).height, greaterThanOrEqualTo(44));
    }
    expect(find.byType(NoteStrip), findsOneWidget, reason: 'the toolbar stays as it was');
  }, platform: TargetPlatform.iOS);
}
