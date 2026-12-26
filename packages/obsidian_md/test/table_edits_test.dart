// The visual table editor's edits (internal PARITY M7): each changes only its slice of the source
// (a cell, a line, a column's slice of each line), in plain, quoted and CRLF tables.
import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

/// [note]'s first table block, edited by [edit]; the whole note after.
String edited(String note, List<TextEdit> Function(TableEdits t) edit) {
  var offset = 0;
  for (final b in splitBlocks(note)) {
    final t = TableEdits.of(b);
    if (t != null) {
      final source = EditResult(edit(t), SourceRange.at(0)).applyTo(b.source);
      return note.substring(0, offset) + source + note.substring(offset + b.source.length);
    }
    offset += b.source.length;
  }
  fail('no table in $note');
}

const table = 'Intro\n\n| A | B |\n| --- | :-: |\n| 1 | 2 |\n| 3 | 4 |\n\nAfter\n';

void main() {
  test('a cell edit replaces only that cell, its pipes escaped and its lines joined', () {
    expect(
      edited(table, (t) => t.setCell(1, 1, 'two|x\nmore')),
      table.replaceFirst('| 2 |', r'| two\|x more |'),
    );
    expect(edited(table, (t) => t.setCell(0, 0, 'Name')), table.replaceFirst('| A |', '| Name |'));
    expect(edited(table, (t) => t.setCell(2, 0, '3')), table, reason: 'unchanged text: no edit');
    expect(edited(table, (t) => t.setCell(2, 0, '')), table.replaceFirst('| 3 |', '|  |'));
  });

  test('an empty cell gets spaces around its text; a short row gets the cells it lacks', () {
    expect(
      edited('| A | B |\n|---|---|\n||   |\n', (t) => t.setCell(1, 0, 'x')),
      '| A | B |\n|---|---|\n| x |   |\n',
    );
    expect(
      edited('| A | B |\n|---|---|\n|   |   |\n', (t) => t.setCell(1, 1, 'y')),
      '| A | B |\n|---|---|\n|   | y |\n',
    );
    expect(
      edited('| A | B | C |\n|---|---|---|\n| 1 |\n', (t) => t.setCell(1, 2, 'z')),
      '| A | B | C |\n|---|---|---|\n| 1 |   | z |\n',
    );
  });

  test('rows go in and out as whole lines', () {
    expect(edited(table, (t) => t.insertRow(0)), table.replaceFirst('| 1 |', '|   |   |\n| 1 |'));
    expect(edited(table, (t) => t.insertRow(2)), table.replaceFirst('| 3 | 4 |\n', '| 3 | 4 |\n|   |   |\n'));
    expect(edited(table, (t) => t.deleteRow(0)), table.replaceFirst('| 1 | 2 |\n', ''));
    expect(edited(table, (t) => t.deleteRow(1)), table.replaceFirst('| 3 | 4 |\n', ''));
    expect(edited('| A |\n|---|\n', (t) => t.insertRow(0)), '| A |\n|---|\n|   |\n');
    expect(
      edited('| A |\n|---|\n| 1 |', (t) => t.deleteRow(0)),
      '| A |\n|---|',
      reason: 'the last line, no newline',
    );
  });

  test('columns go in and out of every line', () {
    expect(
      edited(table, (t) => t.insertColumn(1)),
      'Intro\n\n| A |   | B |\n| --- | --- | :-: |\n| 1 |   | 2 |\n| 3 |   | 4 |\n\nAfter\n',
    );
    expect(
      edited(table, (t) => t.insertColumn(2)),
      'Intro\n\n| A | B |   |\n| --- | :-: | --- |\n| 1 | 2 |   |\n| 3 | 4 |   |\n\nAfter\n',
    );
    expect(edited(table, (t) => t.deleteColumn(0)), 'Intro\n\n| B |\n| :-: |\n| 2 |\n| 4 |\n\nAfter\n');
    expect(edited(table, (t) => t.deleteColumn(1)), 'Intro\n\n| A |\n| --- |\n| 1 |\n| 3 |\n\nAfter\n');
    expect(
      edited('| A |\n|---|\n| 1 |\n', (t) => t.deleteColumn(0)),
      '| A |\n|---|\n| 1 |\n',
      reason: 'the only column stays',
    );
  });

  test('tables without outer pipes', () {
    const bare = 'A | B\n--- | ---\n1 | 2\n';
    expect(edited(bare, (t) => t.insertColumn(0)), '|   | A | B\n|---| --- | ---\n|   | 1 | 2\n');
    expect(edited(bare, (t) => t.insertColumn(1)), 'A |   | B\n--- | --- | ---\n1 |   | 2\n');
    expect(edited(bare, (t) => t.insertColumn(2)), 'A | B | \n--- | --- | ---\n1 | 2 | \n');
    expect(edited(bare, (t) => t.deleteColumn(0)), 'B\n---\n2\n');
    expect(edited(bare, (t) => t.deleteColumn(1)), 'A\n---\n1\n');
  });

  test('alignment rewrites the delimiter cell, keeping its dashes', () {
    expect(
      edited(table, (t) => t.setAlignment(0, TableAlignment.right)),
      table.replaceFirst('| --- |', '| ---: |'),
    );
    expect(edited(table, (t) => t.setAlignment(1, TableAlignment.none)), table.replaceFirst(':-:', '---'));
    expect(edited(table, (t) => t.setAlignment(1, TableAlignment.left)), table.replaceFirst(':-:', ':---'));
    expect(
      edited(table, (t) => t.setAlignment(0, TableAlignment.center)),
      table.replaceFirst('| --- |', '| :---: |'),
    );
  });

  test('a quoted table keeps its markers on new rows; CRLF lines stay whole', () {
    const quoted = '> | A | B |\n> | --- | --- |\n> | 1 | 2 |\n';
    expect(edited(quoted, (t) => t.insertRow(1)), '$quoted> |   |   |\n');
    expect(edited(quoted, (t) => t.insertRow(0)), '> | A | B |\n> | --- | --- |\n> |   |   |\n> | 1 | 2 |\n');
    expect(edited(quoted, (t) => t.setCell(1, 0, 'one')), quoted.replaceFirst('| 1 |', '| one |'));
    const crlf = '| A |\r\n|---|\r\n| 1 |\r\n| 2 |\r\n';
    expect(edited(crlf, (t) => t.deleteRow(0)), '| A |\r\n|---|\r\n| 2 |\r\n');
    expect(edited('| A |\r\n|---|\r\n| 1 |', (t) => t.deleteRow(0)), '| A |\r\n|---|');
  });

  test('escaping keeps escaped pipes and backslashes', () {
    expect(escapeTablePipes(r'a|b\|c\\'), r'a\|b\|c\\');
  });

  group('moves (the table editor\'s handles)', () {
    test('a row moves down or up; only the rows between change, the header stays', () {
      const t = '| A | B |\n| --- | --- |\n| 1 | one |\n| 2 | two |\n| 3 | three |\n';
      expect(
        edited(t, (e) => e.moveRow(0, 2)),
        '| A | B |\n| --- | --- |\n| 2 | two |\n| 3 | three |\n| 1 | one |\n',
      );
      expect(
        edited(t, (e) => e.moveRow(2, 0)),
        '| A | B |\n| --- | --- |\n| 3 | three |\n| 1 | one |\n| 2 | two |\n',
      );
      expect(edited(t, (e) => e.moveRow(1, 1)), t, reason: 'in place: no edit');
      expect(edited(t, (e) => e.moveRow(0, 3)), t, reason: 'past the end: no edit');
    });

    test('a row in a quote keeps each line\'s prefix; CRLF stays', () {
      expect(
        edited('> | A |\n> |---|\n> | 1 |\n> | 2 |\n', (e) => e.moveRow(1, 0)),
        '> | A |\n> |---|\n> | 2 |\n> | 1 |\n',
      );
      expect(
        edited('| A |\r\n|---|\r\n| 1 |\r\n| 2 |\r\n', (e) => e.moveRow(0, 1)),
        '| A |\r\n|---|\r\n| 2 |\r\n| 1 |\r\n',
      );
    });

    test('a column moves in every line, its alignment and spaces with it', () {
      expect(
        edited(table, (e) => e.moveColumn(0, 1)),
        'Intro\n\n| B | A |\n| :-: | --- |\n| 2 | 1 |\n| 4 | 3 |\n\nAfter\n',
      );
      expect(
        edited('| A | B | C |\n|---|---|--:|\n| a | bb | c |\n', (e) => e.moveColumn(2, 0)),
        '| C | A | B |\n|--:|---|---|\n| c | a | bb |\n',
      );
    });

    test('a column moves in tables without outer pipes, with escaped pipes, short rows', () {
      expect(edited('A | B\n--- | ---\n1 | 2\n', (e) => e.moveColumn(0, 1)), 'B | A\n--- | ---\n2 | 1\n');
      expect(
        edited(
          r'| A | B |'
          '\n|---|---|\n'
          r'| a\|b | c |'
          '\n',
          (e) => e.moveColumn(1, 0),
        ),
        r'| B | A |'
        '\n|---|---|\n'
        r'| c | a\|b |'
        '\n',
      );
      expect(
        edited('| A | B | C |\n|---|---|---|\n| 1 |\n', (e) => e.moveColumn(0, 2)),
        '| B | C | A |\n|---|---|---|\n|   |   | 1 |\n',
        reason: 'the short row gets its empty cells',
      );
    });
  });

  group('cellAt (the caret in a table goes to its cell)', () {
    final t = TableEdits.of(splitBlocks('| Name | Size |\n| --- | --- |\n| apple | 3 |\n| fig |\n').first)!;
    final s = t.block.source;

    test('a cell and the offset in its text', () {
      expect(t.cellAt(s.indexOf('Name')), (row: 0, column: 0, offset: 0));
      expect(t.cellAt(s.indexOf('ame')), (row: 0, column: 0, offset: 1));
      expect(t.cellAt(s.indexOf('Size') + 4), (row: 0, column: 1, offset: 4));
      expect(t.cellAt(s.indexOf('3')), (row: 1, column: 1, offset: 0));
      expect(t.cellAt(s.indexOf('pple')), (row: 1, column: 0, offset: 1));
    });

    test('the pipes and spaces: the nearest cell\'s edge', () {
      expect(t.cellAt(0), (row: 0, column: 0, offset: 0), reason: 'before the first pipe');
      expect(t.cellAt(s.indexOf('| Size')), (row: 0, column: 0, offset: 4), reason: 'just before a pipe');
      expect(t.cellAt(s.indexOf('| Size') + 1), (row: 0, column: 1, offset: 0), reason: 'just after it');
      expect(t.cellAt(s.indexOf('| 3 |') + 5), (row: 1, column: 1, offset: 1), reason: 'after the last pipe');
    });

    test('the delimiter row is the header\'s; a short row\'s missing cell is empty', () {
      expect(t.cellAt(s.indexOf('---')), (row: 0, column: 0, offset: 4));
      expect(t.cellAt(s.indexOf('fig |') + 5), (row: 2, column: 0, offset: 3));
      expect(t.cellAt(s.length + 5), isNull);
    });
  });
}
