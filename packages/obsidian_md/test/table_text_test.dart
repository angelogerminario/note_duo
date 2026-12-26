// A table's text as the caret sees it (internal EDITOR §6): the cells in
// reading order, everything between them atomic, typing a slice of the source.
import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

TableText textOf(String source) => TableText.of(splitBlocks(source).first)!;

/// [source] with `insert` typed over `[from, to)` (the caret after it shown as `^`).
String typed(String source, int from, int to, String insert, {bool composing = false}) {
  final r = textOf(source).input(from, to, insert, composing: composing);
  if (r == null) return 'refused';
  final out = r.applyTo(source);
  return '${out.substring(0, r.selection.start)}^${out.substring(r.selection.start)}';
}

const plain = '| A | B |\n| --- | --- |\n| 1 | two |\n';

void main() {
  test('cells in reading order, the header first; the caret goes in each one’s text', () {
    final t = textOf(plain);
    expect([for (final c in t.cells) c.text.of(plain)], ['A', 'B', '1', 'two']);
    expect([for (final c in t.cells) (c.row, c.column)], [(0, 0), (0, 1), (1, 0), (1, 1)]);
    expect(t.rowCount, 2);
    expect(t.cell(1, 1)!.content.of(plain), 'two');
    expect(t.indexAt(plain.indexOf('two') + 3), 3, reason: 'its end too');
    expect(t.indexAt(plain.indexOf('two') + 4), -1, reason: 'the padding before the pipe');
  });

  test('spaces typed after a cell’s text are its own; the one before the pipe is padding', () {
    const s = '| A | B |\n| --- | --- |\n| hi  | x|\n';
    final t = textOf(s);
    expect(t.cell(1, 0)!.text.of(s), 'hi ', reason: 'one of the two spaces is padding');
    expect(t.cell(1, 0)!.content.of(s), 'hi');
    expect(t.cell(1, 1)!.text.of(s), 'x', reason: 'no padding: up to the pipe');
    expect(t.cell(1, 1)!.padded, isFalse);
  });

  test('an empty cell is one place, by its closing pipe', () {
    const s = '| A | B |\n| --- | --- |\n|   || x |\n';
    final t = textOf(s);
    final first = t.cell(1, 0)!, second = t.cell(1, 1)!;
    expect(first.text.isEmpty, isTrue);
    expect(first.text.start, s.indexOf('|   |') + 3);
    expect(second.text.start, s.indexOf('||') + 1);
    expect(t.cell(1, 2), isNull, reason: 'only as many cells as columns');
  });

  test('a row without outer pipes: its last cell goes to the line’s end', () {
    const s = 'Name | Value\n--- | ---\nx | 1  \n';
    final t = textOf(s);
    expect([for (final c in t.cells) c.text.of(s)], ['Name', 'Value', 'x', '1  ']);
  });

  test('snap: pipes, padding, the line’s edges and the delimiter row go into a cell', () {
    final t = textOf(plain);
    final b = plain.indexOf('B'), one = plain.indexOf('1'), two = plain.indexOf('two');
    expect(t.snap(0), plain.indexOf('A'), reason: 'the first pipe: the first cell');
    expect(t.snap(b - 1), b, reason: 'the space after a pipe: the cell after');
    expect(t.snap(b - 2), plain.indexOf('A') + 1, reason: 'a pipe: the cell before');
    expect(t.snap(b + 3), b + 1, reason: 'the line’s end: its last cell');
    expect(t.snap(plain.indexOf('---') + 1), plain.indexOf('A') + 1, reason: 'the delimiter: the header');
    expect(t.snap(plain.indexOf('--- |\n|') + 1), b + 1, reason: 'under B');
    expect(t.snap(one - 2), one, reason: 'a row’s start');
    expect(t.snap(plain.length - 1), two + 3);
    expect(t.snap(two + 1), two + 1, reason: 'inside a cell it stays');
  });

  test('snap in a quote: the line’s prefix goes to its first cell', () {
    const s = '> | A | B |\n> | - | - |\n> | 1 | 2 |\n';
    final t = textOf(s);
    expect(t.snap(s.indexOf('> | 1')), s.indexOf('1'));
  });

  test('typing in a cell is a slice of the source', () {
    final two = plain.indexOf('two');
    expect(typed(plain, two + 3, two + 3, 's'), plain.replaceFirst('two |', 'twos^ |'));
    expect(typed(plain, two, two + 3, '2'), plain.replaceFirst('two |', '2^ |'));
    expect(typed(plain, two + 2, two + 3, ''), plain.replaceFirst('two |', 'tw^ |'));
  });

  test('a pipe typed is escaped (not after a backslash); a line break is <br>', () {
    final two = plain.indexOf('two');
    expect(typed(plain, two + 3, two + 3, '|'), plain.replaceFirst('two |', r'two\|^ |'));
    expect(typed(plain, two + 3, two + 3, 'a\nb'), plain.replaceFirst('two |', 'twoa<br>b^ |'));
    const s = '| A |\n| - |\n| x\\ |\n';
    final x = s.indexOf(r'x\');
    expect(typed(s, x + 2, x + 2, '|'), s.replaceFirst(r'x\ |', r'x\|^ |'));
    expect(cellText(r'a|b\|c'), r'a\|b\|c');
    expect(cellText('a\r\nb'), 'a<br>b');
  });

  test('an empty cell gets a space each side of what is typed', () {
    const s = '| A | B |\n| --- | --- |\n|   ||\n';
    final t = textOf(s);
    final first = t.cell(1, 0)!.text.start, second = t.cell(1, 1)!.text.start;
    expect(typed(s, first, first, 'x'), s.replaceFirst('|   ||', '| x^ ||'));
    expect(typed(s, second, second, 'y'), s.replaceFirst('|   ||', '|   | y^ |'));
    const bare = 'A | B | C\n--- | --- | ---\na |  | c\n';
    final middle = textOf(bare).cell(1, 1)!.text.start;
    expect(typed(bare, middle, middle, 'x'), 'A | B | C\n--- | --- | ---\na | x^ | c\n');
  });

  test('a space typed at the end of a cell without padding stays the cell’s', () {
    const s = '| A |\n| - |\n| hi|\n';
    final end = s.indexOf('hi') + 2;
    expect(typed(s, end, end, ' '), s.replaceFirst('hi|', 'hi ^ |'));
    final after = textOf(s.replaceFirst('hi|', 'hi  |'));
    expect(after.cell(1, 0)!.text.end, end + 1, reason: 'the caret after the space is in the cell');
  });

  test('a key reaching out of a cell is refused; IME composing goes in as typed', () {
    final two = plain.indexOf('two');
    expect(typed(plain, two - 1, two, ''), 'refused', reason: 'Backspace at a cell’s start');
    expect(typed(plain, two + 3, two + 4, ''), 'refused', reason: 'Delete at its end');
    expect(typed(plain, two + 3, two + 3, '|', composing: true), plain.replaceFirst('two |', 'two|^ |'));
  });

  test('across cells: the first takes the text, the ones after are emptied', () {
    final a = plain.indexOf('A'), one = plain.indexOf('1'), two = plain.indexOf('two');
    expect(typed(plain, a, two + 1, 'z'), '| z^ |  |\n| --- | --- |\n|  | wo |\n');
    expect(typed(plain, one, two + 3, ''), plain.replaceFirst('| 1 | two |', '| ^ |  |'));
  });
}
