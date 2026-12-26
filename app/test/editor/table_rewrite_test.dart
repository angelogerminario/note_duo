// Tables as text (internal EDITOR §6): a grid table's cells are the
// note's own text. One caret goes through them as through lines, the keyboard types into the
// note (no field of their own), a cell keeps its look while edited; grips move rows and
// columns, "+" buttons add them. Mock notes only.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/line_painters.dart' show CaretPainter;

import 'support.dart';

const note = 'Top\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |\n\nEnd\n';

Finder cell(String text) => find.text(text, findRichText: true);
final rowGrip = find.byKey(const ValueKey('table-row-grip'));
final columnGrip = find.byKey(const ValueKey('table-column-grip'));

/// The note's caret, wherever it is drawn (a cell draws it with the editor's painter).
final caret = find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is CaretPainter);

int at(String find, [int plus = 0]) => note.indexOf(find) + plus;

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
}

Future<void> key(WidgetTester t, LogicalKeyboardKey k, {bool shift = false}) async {
  if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await t.sendKeyEvent(k);
  if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await settle(t);
}

Future<void> pickMenu(WidgetTester t, String item) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(find.text(item));
  // The menu hides (its animation), then its future completes.
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
  await settle(t);
}

void main() {
  editorTest('a tap in a cell puts the note’s caret there: the table stays a table, one caret', note, (
    t,
    h,
  ) async {
    await t.tap(cell('2'));
    await settle(t);
    expect(h.editor.hasFocus, isTrue, reason: 'the note itself is edited');
    expect(h.editor.ime.attached, isTrue, reason: 'its keyboard');
    expect(h.editor.doc.selection, TextSel.collapsed(at('2', 1)));
    expect(find.byType(Table), findsOneWidget);
    expect(caret, findsOneWidget);
    expect(find.byType(EditableText), findsNothing, reason: 'no field of its own');
  }, platform: TargetPlatform.iOS);

  editorTest(
    'a tap under a short cell in a tall row is that cell’s',
    'Top\n\n| A | B |\n| --- | --- |\n| 1 | ${'word ' * 80}|\n\nEnd\n',
    (t, h) async {
      final long = t.getRect(find.textContaining('word word', findRichText: true));
      await t.tapAt(Offset(t.getCenter(cell('1')).dx, long.bottom - 4));
      await settle(t);
      final text = h.editor.doc.text;
      expect(h.editor.doc.selection, TextSel.collapsed(text.indexOf('| 1') + 3));
    },
    platform: TargetPlatform.iOS,
  );

  editorTest('typing goes into the cell’s text: same look, a pipe escaped, one undo', note, (t, h) async {
    await caretAt(t, h.editor, at('2', 1));
    final style = t.widget<RichText>(cell('2')).text.style;
    await typeKeys(t, h.editor, 'x|y');
    expect(h.editor.doc.text, note.replaceFirst('| 2 |', r'| 2x\|y |'));
    expect(h.editor.doc.selection, TextSel.collapsed(at('2', 5)));
    expect(find.byType(Table), findsOneWidget);
    expect(t.widget<RichText>(cell(r'2x\|y')).text.style, style, reason: 'the cell keeps its look');
    expect(keyboard(h.editor).text, h.editor.doc.text, reason: 'the keyboard has the note');
    h.editor.commands.undo();
    await settle(t);
    expect(h.editor.doc.text, note);
  });

  editorTest('Backspace at a cell’s start does nothing; in it, deletes', note, (t, h) async {
    await caretAt(t, h.editor, at('2'));
    await send(t, h.editor, backspace(h.editor));
    expect(h.editor.doc.text, note);
    expect(h.editor.doc.selection, TextSel.collapsed(at('2')));
    expect(keyboard(h.editor).text, note, reason: 'the keyboard got the note back');
    await caretAt(t, h.editor, at('2', 1));
    await send(t, h.editor, backspace(h.editor));
    expect(h.editor.doc.text, note.replaceFirst('| 2 |', '|  |'));
  });

  editorTest('↓ goes through the rows and out past the blank line; ↑ back', note, (t, h) async {
    await caretAt(t, h.editor, 1); // in "Top"
    await key(t, LogicalKeyboardKey.arrowDown); // the blank line
    await key(t, LogicalKeyboardKey.arrowDown);
    expect(h.editor.doc.selection.head, inInclusiveRange(at('A'), at('A', 1)), reason: 'the header');
    await key(t, LogicalKeyboardKey.arrowDown);
    expect(h.editor.doc.selection.head, inInclusiveRange(at('1'), at('1', 1)));
    await key(t, LogicalKeyboardKey.arrowDown);
    expect(h.editor.doc.selection.head, inInclusiveRange(at('3'), at('3', 1)));
    await key(t, LogicalKeyboardKey.arrowDown);
    expect(h.editor.doc.selection.head, at('|\n\nEnd', 2), reason: 'the blank line under it');
    await key(t, LogicalKeyboardKey.arrowUp);
    expect(h.editor.doc.selection.head, inInclusiveRange(at('3'), at('3', 1)), reason: 'the last row');
    await key(t, LogicalKeyboardKey.arrowUp);
    await key(t, LogicalKeyboardKey.arrowUp);
    await key(t, LogicalKeyboardKey.arrowUp);
    expect(h.editor.doc.selection.head, at('\n\n|', 1), reason: 'the blank line over it');
    expect(h.editor.doc.text, note);
  }, platform: TargetPlatform.macOS);

  editorTest('→ and ← go cell to cell, and out of the table', note, (t, h) async {
    await caretAt(t, h.editor, at('2'));
    await key(t, LogicalKeyboardKey.arrowLeft);
    expect(h.editor.doc.selection, TextSel.collapsed(at('1', 1)), reason: 'the cell before, at its end');
    await key(t, LogicalKeyboardKey.arrowRight);
    expect(h.editor.doc.selection, TextSel.collapsed(at('2')));
    h.editor.select(TextSel.collapsed(at('4', 1)));
    await key(t, LogicalKeyboardKey.arrowRight);
    expect(h.editor.doc.selection.head, at('|\n\nEnd', 2));
  }, platform: TargetPlatform.macOS);

  editorTest('Tab selects the next cell’s text; past the last, a new row', note, (t, h) async {
    await caretAt(t, h.editor, at('A'));
    for (final next in ['B', '1', '2', '3', '4']) {
      await key(t, LogicalKeyboardKey.tab);
      final s = h.editor.doc.selection;
      expect(h.editor.doc.text.substring(s.start, s.end), next, reason: 'to type over');
    }
    await key(t, LogicalKeyboardKey.tab);
    expect(h.editor.doc.text, note.replaceFirst('| 3 | 4 |\n', '| 3 | 4 |\n|   |   |\n'));
    await key(t, LogicalKeyboardKey.tab, shift: true);
    final s = h.editor.doc.selection;
    expect(h.editor.doc.text.substring(s.start, s.end), '4');
  }, platform: TargetPlatform.macOS);

  editorTest('Return goes down; under the last row a new one; Return on it again leaves', note, (t, h) async {
    await caretAt(t, h.editor, at('1', 1));
    await send(t, h.editor, insert(h.editor, '\n'));
    expect(h.editor.doc.selection, TextSel.collapsed(at('3', 1)));
    expect(h.editor.doc.text, note, reason: 'no line break typed');
    await send(t, h.editor, insert(h.editor, '\n'));
    expect(h.editor.doc.text, note.replaceFirst('| 3 | 4 |\n', '| 3 | 4 |\n|   |   |\n'));
    await typeKeys(t, h.editor, 'five');
    expect(h.editor.doc.text, note.replaceFirst('| 3 | 4 |\n', '| 3 | 4 |\n| five |   |\n'));
    await send(t, h.editor, insert(h.editor, '\n'));
    await send(t, h.editor, insert(h.editor, '\n'));
    expect(h.editor.doc.text, note.replaceFirst('| 3 | 4 |\n', '| 3 | 4 |\n| five |   |\n'), reason: 'out');
    expect(h.editor.doc.selection.head, h.editor.doc.text.indexOf('End'));
    expect(keyboard(h.editor).text, h.editor.doc.text);
  });

  editorTest('Shift-Return breaks the cell’s line (<br>), drawn as a line break', note, (t, h) async {
    await caretAt(t, h.editor, at('2', 1));
    await key(t, LogicalKeyboardKey.enter, shift: true);
    await typeKeys(t, h.editor, 'two');
    expect(h.editor.doc.text, note.replaceFirst('| 2 |', '| 2<br>two |'));
    h.editor.select(TextSel.collapsed(at('End')));
    await settle(t);
    expect(cell('2\ntwo'), findsOneWidget, reason: 'out of the cell: a line break, no marker');
  }, platform: TargetPlatform.macOS);

  editorTest('Escape takes the caret out, after the table', note, (t, h) async {
    await caretAt(t, h.editor, at('3'));
    await key(t, LogicalKeyboardKey.escape);
    expect(h.editor.doc.selection.head, at('End'));
    expect(h.editor.doc.text, note);
  }, platform: TargetPlatform.macOS);

  editorTest(
    'out of a table ending the note: a new line after a blank one',
    'Top\n\n| A |\n| --- |\n| 1 |\n',
    (t, h) async {
      await caretAt(t, h.editor, 'Top\n\n| A |\n| --- |\n| '.length);
      await key(t, LogicalKeyboardKey.escape);
      expect(
        h.editor.doc.text,
        'Top\n\n| A |\n| --- |\n| 1 |\n\n',
        reason: 'a line right under it would be a row',
      );
      expect(h.editor.doc.selection.head, h.editor.doc.text.length);
    },
    platform: TargetPlatform.macOS,
  );

  editorTest('the caret’s cell shows its markers, dimmed; the others don’t', '| **b** | c |\n| - | - |\n', (
    t,
    h,
  ) async {
    await caretAt(t, h.editor, 4); // in "b"
    expect(cell('**b**'), findsOneWidget);
    h.editor.select(const TextSel.collapsed(10)); // in "c"
    await settle(t);
    expect(cell('b'), findsOneWidget);
    expect(cell('**b**'), findsNothing);
  });

  editorTest(
    'the columns stay put as the caret goes into a cell with markers',
    'x\n\n| **Tram 28** to the castle | Lisbon |\n| - | - |\n| a | b |\n',
    (t, h) async {
      await caretAt(t, h.editor, 0);
      final before = t.getRect(cell('Lisbon'));
      h.editor.select(const TextSel.collapsed(5)); // in "Tram"
      await settle(t);
      expect(cell('**Tram 28** to the castle'), findsOneWidget, reason: 'its markers shown');
      expect(t.getRect(cell('Lisbon')).left, before.left, reason: 'no column moved');
    },
  );

  editorTest('a selection across cells tints them; Backspace empties them, the table kept', note, (
    t,
    h,
  ) async {
    await caretAt(t, h.editor, at('1'));
    h.editor.select(TextSel(at('1'), at('4', 1)));
    await settle(t);
    await key(t, LogicalKeyboardKey.backspace);
    expect(h.editor.doc.text, note.replaceFirst('| 1 | 2 |\n| 3 | 4 |', '|  |  |\n|  |  |'));
    expect(find.byType(Table), findsOneWidget);
  }, platform: TargetPlatform.macOS);

  editorTest('the caret’s cell shows its row’s and column’s grips: dragged, they move them', note, (
    t,
    h,
  ) async {
    await caretAt(t, h.editor, at('1', 1));
    await settle(t);
    expect(rowGrip, findsOneWidget);
    expect(columnGrip, findsOneWidget);
    final rowHeight = t.getCenter(cell('3')).dy - t.getCenter(cell('1')).dy;
    await t.drag(rowGrip, Offset(0, rowHeight * 1.4));
    await settle(t);
    final moved = note.replaceFirst('| 1 | 2 |\n| 3 | 4 |', '| 3 | 4 |\n| 1 | 2 |');
    expect(h.editor.doc.text, moved);
    expect(h.editor.doc.selection, TextSel.collapsed(moved.indexOf('1 |') + 1), reason: 'with its row');

    // Frames between the moves, as on a device: the row grip goes when the column's drag
    // starts, and the column's grip must stay the same (it ended the drag).
    final columnWidth = t.getCenter(cell('B')).dx - t.getCenter(cell('A')).dx;
    final gesture = await t.startGesture(t.getCenter(columnGrip));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(columnWidth * 0.14, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(t);
    final text = 'Top\n\n| B | A |\n| --- | --- |\n| 4 | 3 |\n| 2 | 1 |\n\nEnd\n';
    expect(h.editor.doc.text, text);
    expect(h.editor.doc.selection, TextSel.collapsed(text.indexOf('1 |') + 1), reason: 'with its column');
  }, platform: TargetPlatform.iOS);

  editorTest('under the pointer: a tap on a grip opens its menu (move a row, align a column)', note, (
    t,
    h,
  ) async {
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(cell('1')));
    await settle(t);
    expect(rowGrip, findsOneWidget);
    await t.tap(rowGrip, kind: PointerDeviceKind.mouse);
    await pickMenu(t, 'Move Row Down');
    expect(h.editor.doc.text, note.replaceFirst('| 1 | 2 |\n| 3 | 4 |', '| 3 | 4 |\n| 1 | 2 |'));

    await mouse.moveTo(t.getCenter(cell('B')));
    await settle(t);
    await t.tap(columnGrip, kind: PointerDeviceKind.mouse);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Align Column'));
    await pickMenu(t, 'Right');
    expect(h.editor.doc.text, contains('| --- | ---: |'));
    await mouse.removePointer();
  }, platform: TargetPlatform.macOS);

  editorTest('"+" adds a row at the bottom and a column at the right, the caret in them', note, (t, h) async {
    await caretAt(t, h.editor, at('4', 1));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('table-add-row')));
    await settle(t);
    expect(h.editor.doc.text, note.replaceFirst('| 3 | 4 |\n', '| 3 | 4 |\n|   |   |\n'));
    await typeKeys(t, h.editor, 'C');
    expect(h.editor.doc.text, contains('| 3 | 4 |\n|   | C |\n'), reason: 'typed in the new row');
    await t.tap(find.byKey(const ValueKey('table-add-column')));
    await settle(t);
    expect(h.editor.doc.text, startsWith('Top\n\n| A | B |   |\n| --- | --- | --- |\n'));
    await typeKeys(t, h.editor, 'D');
    expect(h.editor.doc.text, contains('|   | C | D |\n'));
  }, platform: TargetPlatform.iOS);

  editorTest('the cell menu inserts rows and columns, the caret kept', note, (t, h) async {
    Future<void> menu(String text, String item) async {
      await t.tapAt(t.getCenter(cell(text)), buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
      await pickMenu(t, item);
    }

    await menu('2', 'Insert Row Below');
    expect(h.editor.doc.text, note.replaceFirst('| 1 | 2 |\n', '| 1 | 2 |\n|   |   |\n'));
    await menu('A', 'Insert Column Right');
    expect(h.editor.doc.text, startsWith('Top\n\n| A |   | B |\n| --- | --- | --- |\n| 1 |   | 2 |\n'));
    expect(h.editor.doc.text, endsWith('\n\nEnd\n'));
  }, platform: TargetPlatform.macOS);

  editorTest('Edit as Markdown shows the source until the caret leaves the table', note, (t, h) async {
    await t.tapAt(t.getCenter(cell('2')), buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await pickMenu(t, 'Edit as Markdown');
    expect(find.byType(Table), findsNothing);
    h.editor.select(TextSel.collapsed(at('| 2')));
    await settle(t);
    expect(h.editor.doc.selection.head, at('| 2'), reason: 'the caret goes on the pipes');
    expect(find.byType(Table), findsNothing);
    h.editor.select(TextSel.collapsed(at('End')));
    await settle(t);
    expect(find.byType(Table), findsOneWidget);
    h.editor.select(TextSel.collapsed(at('| 3')));
    await settle(t);
    expect(find.byType(Table), findsOneWidget, reason: 'back in: a table, the caret in a cell');
    expect(h.editor.doc.selection.head, at('3'));
  }, platform: TargetPlatform.macOS);

  editorTest('a read-only note has no grips and no caret in a cell', note, readOnly: true, (t, h) async {
    await t.tap(cell('1'));
    await settle(t);
    expect(rowGrip, findsNothing);
    expect(caret, findsNothing);
    expect(find.byType(Table), findsOneWidget);
  }, platform: TargetPlatform.iOS);
}
