import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

Footnotes _of(List<SourceBlock> blocks) => Footnotes.of(blocks);

void main() {
  test('marks are numbered in the order met, named and inline alike', () {
    final blocks = splitBlocks(
      'One[^b] two^[in *here*] three[^a], again[^B].\n\n[^a]: A\n[^b]: B\n[^c]: C\n',
    );
    final notes = _of(blocks);
    expect(
      [
        for (final l in ['b', 'a', 'c']) notes[l]!.number,
      ],
      [1, 3, 4],
      reason: 'an orphan last',
    );
    expect(notes['a']!.text, 'A');
    final inline = parseInline(
      blocks.first.source,
    ).firstWhere((n) => n.name == null && n.kind == InlineKind.footnoteRef);
    final met = notes.of(blocks.first, inline, 0)!;
    expect((met.number, met.text), (2, 'in *here*'));
  });

  test('a definition’s indented lines go with it; a mark without one has no text', () {
    final notes = _of(splitBlocks('x[^1] y[^2]\n\n[^1]: First\n    more\n\n    last\nText\n'));
    expect(notes['1']!.text, 'First\nmore\n\nlast');
    expect((notes['2']!.number, notes['2']!.text), (2, null));
  });

  test('marks in a table’s cells count, in code and escaped they don’t', () {
    final blocks = splitBlocks(
      '`^[no]` \\[^no]\n\n| a[^x] | ^[in] |\n| --- | --- |\n| b | c |\n\n```\n[^z]\n```\n',
    );
    final notes = _of(blocks);
    final table = blocks.firstWhere((b) => b.kind == BlockKind.table);
    final cell = TableText.of(table)!.cells[1];
    final mark = parseInline(cell.text.of(table.source)).first;
    expect((notes['x']!.number, notes.of(table, mark, cell.text.start)!.number), (1, 2));
    expect((notes['no'], notes['z']), (null, null));
    expect(_of(splitBlocks('plain\n')), same(Footnotes.none));
  });
}
