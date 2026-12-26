// Charts from tables (FILE_FORMATS.md, Obsidian Charts' format): found among a note's blocks,
// added and taken away as slices of the note, the fence's settings changed line by line, the
// table's cells read as labels and numbers.
import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

const table = '| Month | Sales |\n| --- | --- |\n| Jan | 120 |\n| **Feb** | 1,500.5 |\n| [[Mar]] | n/a |\n';
const fence = '```chart\ntype: bar\nid: sales\nlayout: columns\nbeginAtZero: true\n```\n';
const charted = 'Intro\n\n$table\n^sales\n\n${fence}After\n';

List<int> startsOf(List<SourceBlock> blocks) {
  var at = 0;
  return [for (final b in blocks) (at, at += b.source.length).$1];
}

String apply(String note, TextEdit e) => EditResult([e], SourceRange.at(0)).applyTo(note);

/// [note] with its first table charted (`abc123` when it needs an id).
String chart(String note) {
  final blocks = splitBlocks(note);
  final i = blocks.indexWhere((b) => b.kind == BlockKind.table);
  return apply(note, chartTable(blocks, startsOf(blocks), i, () => 'abc123')!);
}

void main() {
  test('a table, its block id and a fence naming it are a chart', () {
    final blocks = splitBlocks(charted);
    final [c] = tableCharts(blocks);
    expect(blocks[c.table].kind, BlockKind.table);
    expect(blocks[c.blockId].source, '^sales\n');
    expect(blocks[c.fence].language, 'chart');
    expect((c.id, c.chart.type, c.chart.rows, c.chart.flag('beginAtZero')), ('sales', 'bar', false, true));
  });

  test('no chart without the id, with another id, in a quote, or with the fence elsewhere', () {
    expect(tableCharts(splitBlocks('$table\n$fence')), isEmpty);
    expect(tableCharts(splitBlocks('$table\n^other\n\n$fence')), isEmpty);
    expect(tableCharts(splitBlocks('$table\n^sales\n\nText\n\n$fence')), isEmpty);
    final quoted = [for (final l in '$table\n^sales\n\n$fence'.trimRight().split('\n')) '> $l'].join('\n');
    expect(tableCharts(splitBlocks(quoted)), isEmpty);
    expect(tableCharts(splitBlocks('$table^sales\n$fence')), hasLength(1), reason: 'no blank lines: still');
  });

  test('charting a table adds its id and a bar chart after it, blank lines around', () {
    expect(
      chart('Intro\n\n${table}After\n'),
      'Intro\n\n$table\n^abc123\n\n${newChartFence('abc123', '\n')}\n\nAfter\n',
    );
    expect(chart('$table\nAfter\n'), '$table\n^abc123\n\n${newChartFence('abc123', '\n')}\n\nAfter\n');
    expect(chart(table), '$table\n^abc123\n\n${newChartFence('abc123', '\n')}\n');
    expect(chart(table.trimRight()), '$table\n^abc123\n\n${newChartFence('abc123', '\n')}\n');
    expect(tableCharts(splitBlocks(chart(table))), hasLength(1));
  });

  test('a table with a block id keeps it; CRLF notes get CRLF lines', () {
    expect(chart('$table\n^mine\n\nAfter\n'), '$table\n^mine\n\n${newChartFence('mine', '\n')}\n\nAfter\n');
    final crlf = table.replaceAll('\n', '\r\n');
    final out = chart('$crlf\r\nAfter\r\n');
    expect(out, '$crlf\r\n^abc123\r\n\r\n${newChartFence('abc123', '\r\n')}\r\n\r\nAfter\r\n');
    expect(out.replaceAll('\r\n', ''), isNot(contains('\n')));
  });

  test('taking the chart away leaves the table and its id', () {
    final blocks = splitBlocks(charted);
    final out = apply(charted, unchartTable(blocks, startsOf(blocks), tableCharts(blocks).single));
    expect(out, 'Intro\n\n$table\n^sales\n\nAfter\n');
  });

  test("the fence's settings change line by line; others and nested YAML stay", () {
    const source = '```chart\ntype: bar\nid: "sales"\nseries:\n  - title: x\nwidth: 80%\n```\n';
    final f = ChartFence.of(splitBlocks(source).first)!;
    expect((f.id, f['width'], f['title']), ('sales', '80%', null));
    final out = EditResult(
      f.set({'type': 'line', 'width': null, 'fill': 'true', 'id': 'sales'}),
      SourceRange.at(0),
    ).applyTo(source);
    expect(out, '```chart\ntype: line\nid: "sales"\nseries:\n  - title: x\nfill: true\n```\n');
    expect(f.set({'type': 'bar'}), isEmpty, reason: 'unchanged');
    expect(ChartFence.of(splitBlocks('```js\nx\n```\n').first), isNull);
    expect(ChartFence.of(splitBlocks('```chart\ntype: bar\n').first), isNull, reason: 'unclosed');
  });

  test("a table's labels are its cells' plain text; its values the first number in each", () {
    final t = parseTable(splitBlocks(table).first)!;
    final d = chartData(t, table);
    expect(d.labels, ['Jan', 'Feb', 'Mar']);
    expect([for (final s in d.series) s.title], ['Sales']);
    expect(d.series.single.values, [120.0, 1500.5, null]);
    expect(d.hasValues, isTrue);
    final rows = chartData(t, table, rows: true);
    expect(rows.labels, ['Sales']);
    expect([for (final s in rows.series) s.title], ['Jan', 'Feb', 'Mar']);
  });

  test('numbers are read leniently', () {
    for (final (text, value) in [
      ('12', 12.0),
      ('-3.5', -3.5),
      ('−4', -4.0),
      ('1,234', 1234.0),
      ('1,234,567', 1234567.0),
      ('1.234.567', 1234567.0),
      ('1.234,5', 1234.5),
      ('3,5 kg', 3.5),
      ('12%', 12.0),
      (r'$5.', 5.0),
      ('about 7 days', 7.0),
      ('n/a', null),
      ('', null),
    ]) {
      expect(chartNumber(text), value, reason: text);
    }
  });
}
