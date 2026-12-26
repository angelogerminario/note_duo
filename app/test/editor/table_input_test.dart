// A grid table's cells are text like the rest of the note (internal EDITOR §6):
// the caret goes through them as through lines, what is typed stays a table's.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/keyboard_rules.dart';
import 'package:note_duo/editor/model/motion.dart';
import 'package:note_duo/editor/model/table_input.dart';
import 'package:note_duo/editor/model/text_sel.dart';

const note = 'Intro\n\n| A | B |\n| --- | --- |\n| 1 | two |\n\nAfter\n';

int at(String s, String find, [int plus = 0]) => s.indexOf(find) + plus;

/// [doc]'s text with the edit applied, the caret shown as `^` (a selection as `[…]`).
String shown(EditorDoc doc, DocEdit? edit) {
  if (edit == null) return 'refused';
  doc.replace(edit.from, edit.to, edit.insert, selection: edit.selection);
  final s = doc.selection, t = doc.text;
  if (s.isCollapsed) return '${t.substring(0, s.head)}^${t.substring(s.head)}';
  return '${t.substring(0, s.start)}[${t.substring(s.start, s.end)}]${t.substring(s.end)}';
}

DocEdit typed(EditorDoc doc, int from, int to, String insert) =>
    DocEdit(from, to, insert, TextSel.collapsed(from + insert.length));

void main() {
  group('the caret in a grid table', () {
    test('stands only in cells: pipes, padding and the delimiter row snap into one', () {
      final doc = EditorDoc(note);
      expect(doc.clamp(at(note, '| A')), at(note, 'A'));
      expect(doc.clamp(at(note, '| B |', 4)), at(note, 'B', 1), reason: 'the padding before the pipe');
      expect(doc.clamp(at(note, '| ---')), at(note, 'A', 1), reason: 'the delimiter row: the header above');
      expect(doc.clamp(at(note, 'two', 1)), at(note, 'two', 1));
      doc.gridTables = false;
      expect(doc.clamp(at(note, '| A')), at(note, '| A'), reason: 'source mode: the Markdown');
    });

    test('a table shown as Markdown (Edit as Markdown) is text', () {
      final doc = EditorDoc(note);
      doc.rawTable = doc.blockAt(at(note, '| A')).id;
      expect(doc.clamp(at(note, '| A')), at(note, '| A'));
    });

    test('→ and ← go from cell to cell, and in and out of the table, as from line to line', () {
      final doc = EditorDoc(note);
      expect(charStep(doc, at(note, 'Intro', 5), true), at(note, '\n\n|', 1), reason: 'the blank line');
      expect(charStep(doc, at(note, '\n\n|', 1), true), at(note, 'A'), reason: 'into the first cell');
      expect(charStep(doc, at(note, 'A', 1), true), at(note, 'B'));
      expect(charStep(doc, at(note, 'B', 1), true), at(note, '1'), reason: 'the next row');
      expect(charStep(doc, at(note, 'two', 3), true), at(note, 'two |\n', 6), reason: 'the blank line after');
      expect(charStep(doc, at(note, '1'), false), at(note, 'B', 1));
      expect(charStep(doc, at(note, 'A'), false), at(note, '\n\n|', 1));
    });

    test('words, Home and End stay in the cell', () {
      final doc = EditorDoc(note);
      expect(
        wordStep(doc, at(note, 'two'), false),
        at(note, '1', 1),
        reason: 'at a cell’s start: the one before',
      );
      expect(wordStep(doc, at(note, 'two', 1), true), at(note, 'two', 3));
      expect(wordAt(doc, at(note, 'two', 1)), TextSel(at(note, 'two'), at(note, 'two', 3)));
      expect(doc.lineAround(at(note, 'two', 1)), (at(note, 'two'), at(note, 'two', 3)));
    });
  });

  group('typing in a grid table', () {
    test('goes in the cell, a pipe escaped, a line break <br>', () {
      final end = at(note, 'two', 3);
      expect(shown(EditorDoc(note), typed(EditorDoc(note), end, end, '|')), isNot('refused'));
      final doc = EditorDoc(note);
      expect(shown(doc, tableGuard(doc, typed(doc, end, end, 'a|b'))), note.replaceFirst('two', r'twoa\|b^'));
      final doc2 = EditorDoc(note);
      expect(
        shown(doc2, tableGuard(doc2, typed(doc2, end, end, 'x\ny'))),
        note.replaceFirst('two', 'twox<br>y^'),
      );
    });

    test('a plain change is kept as asked, with its own caret (an auto-pair)', () {
      final doc = EditorDoc(note);
      final end = at(note, 'two', 3);
      final pair = DocEdit(end, end, '()', TextSel.collapsed(end + 1));
      expect(tableGuard(doc, pair), pair);
    });

    test('Backspace at a cell’s start and Delete at its end are refused', () {
      final doc = EditorDoc(note);
      final two = at(note, 'two');
      expect(tableGuard(doc, typed(doc, two - 1, two, '')), isNull);
      expect(tableGuard(doc, typed(doc, two + 3, two + 4, '')), isNull);
      expect(tableGuard(doc, typed(doc, at(note, '1', 1), two, '')), isNull, reason: 'from cell to cell');
    });

    test('a selection out of the table empties the cells it covers and deletes the text outside', () {
      final doc = EditorDoc(note);
      final edit = tableGuard(doc, typed(doc, at(note, 'Intro', 2), at(note, 'B', 1), 'x'));
      expect(shown(doc, edit), 'Inx^\n\n|  |  |\n| --- | --- |\n| 1 | two |\n\nAfter\n');
      final doc2 = EditorDoc(note);
      final down = tableGuard(doc2, typed(doc2, at(note, 'two', 1), at(note, 'After', 2), ''));
      expect(shown(doc2, down), 'Intro\n\n| A | B |\n| --- | --- |\n| 1 | t^ |\n\nter\n');
    });

    test('all of a table, from before it to after it, goes as text', () {
      final doc = EditorDoc(note);
      final edit = tableGuard(doc, typed(doc, at(note, 'Intro', 5), at(note, 'After'), ''));
      expect(shown(doc, edit), 'Intro^After\n');
    });

    test('text typed on the blank line under a table goes on a line of its own', () {
      const s = '| A |\n| - |\n| 1 |\n';
      final doc = EditorDoc(s);
      expect(shown(doc, tableGuard(doc, typed(doc, s.length, s.length, 'x'))), '$s\nx^');
      final doc2 = EditorDoc(s);
      doc2.gridTables = false;
      expect(tableGuard(doc2, typed(doc2, s.length, s.length, 'x')), typed(doc2, s.length, s.length, 'x'));
    });

    test('an edit away from tables is unchanged', () {
      final doc = EditorDoc(note);
      final e = typed(doc, 2, 2, 'x');
      expect(tableGuard(doc, e), e);
    });
  });

  group('keys in a cell', () {
    EditorDoc caretIn(String s, int offset) => EditorDoc(s)..select(TextSel.collapsed(offset));

    test('Tab: the next cell, its text selected; past the last, a new row', () {
      var doc = caretIn(note, at(note, 'A'));
      expect(shown(doc, cellKey(doc, CellKey.next)!.edit), note.replaceFirst('B', '[B]'));
      doc = caretIn(note, at(note, 'two', 1));
      expect(
        shown(doc, cellKey(doc, CellKey.next)!.edit),
        note.replaceFirst('| 1 | two |\n', '| 1 | two |\n|  ^ |   |\n'),
      );
      doc = caretIn(note, at(note, '1'));
      expect(shown(doc, cellKey(doc, CellKey.previous)!.edit), note.replaceFirst('| B', '| [B]'));
    });

    test('Return: the cell below; past the last row a new one; on an empty last row, out', () {
      var doc = caretIn(note, at(note, 'B'));
      expect(shown(doc, cellKey(doc, CellKey.down)!.edit), note.replaceFirst('two', 'two^'));
      doc = caretIn(note, at(note, 'two'));
      final added = cellKey(doc, CellKey.down)!;
      expect(added.leave, isFalse);
      expect(shown(doc, added.edit), note.replaceFirst('| 1 | two |\n', '| 1 | two |\n|   |  ^ |\n'));
      final out = cellKey(doc, CellKey.down)!;
      expect(out.leave, isTrue, reason: 'the empty row goes');
      expect(shown(doc, out.edit), note.replaceFirst('two', 'two^'));
      expect(
        shown(doc, leaveEdit(doc, doc.blockIndexAt(doc.selection.head), forward: true)),
        note.replaceFirst('After', '^After'),
      );
    });

    test('Shift-Return: <br> in the cell', () {
      final doc = caretIn(note, at(note, 'two', 1));
      expect(shown(doc, cellKey(doc, CellKey.lineBreak)!.edit), note.replaceFirst('two', 't<br>^wo'));
    });

    test('out of a table at the note’s end: a new line after a blank one', () {
      const s = '| A |\n| - |\n| 1 |\n';
      final doc = caretIn(s, at(s, '1'));
      expect(shown(doc, leaveEdit(doc, 0, forward: true)), '$s\n^');
      expect(cellKey(EditorDoc('plain'), CellKey.next), isNull);
    });
  });
}
