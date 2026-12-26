import '../blocks/source_block.dart';
import '../blocks/table.dart';
import '../metadata/extract.dart' show inlinePlainText;
import '../source_range.dart';
import 'edit_result.dart';

// A table drawn as a chart (FILE_FORMATS.md, "Charts from tables"): Obsidian Charts' chart
// from a table. The table, then its block id on a line of its own, then a ```chart fence that
// names the id, a blank line between each (Obsidian's rule for a table's block id):
//
//     | Month | Sales |
//     | ----- | ----- |
//     | Jan   | 120   |
//
//     ^sales
//
//     ```chart
//     type: bar
//     id: sales
//     layout: columns
//     beginAtZero: true
//     ```
//
// The table stays the data (Obsidian shows it, the plugin draws the chart under it); the app
// draws the chart in its place.

/// A ```chart fence's settings, read as Obsidian Charts' flat `key: value` lines (nested YAML,
/// a `series:` list, is kept and not read): each key's value and its line in the block's
/// source, so a change is one line's slice.
final class ChartFence {
  const ChartFence._(this.fields, this.close, this.lineEnding);

  /// [b]'s settings; null unless it is a closed ```chart fence outside a quote.
  static ChartFence? of(SourceBlock b) {
    if (b.kind != BlockKind.code || !b.closed || b.quoteLevel > 0 || b.language?.toLowerCase() != 'chart') {
      return null;
    }
    if (!b.isFenced) return null;
    final s = b.source;
    final lines = b.innerLines();
    if (lines.length < 2) return null;
    final fields = <String, ({String value, SourceRange line})>{};
    for (var i = 1; i < lines.length - 1; i++) {
      final m = _setting.firstMatch(lines[i].of(s));
      if (m == null) continue;
      fields.putIfAbsent(m[1]!, () => (value: _unquoted(m[2]!.trim()), line: lines[i]));
    }
    return ChartFence._(fields, lines.last.start, s.contains('\r\n') ? '\r\n' : '\n');
  }

  final Map<String, ({String value, SourceRange line})> fields;

  /// The closing marker's line's start: where a new setting goes.
  final int close;
  final String lineEnding;

  @override
  bool operator ==(Object other) =>
      other is ChartFence &&
      other.close == close &&
      other.lineEnding == lineEnding &&
      other.fields.length == fields.length &&
      fields.entries.every((e) => other.fields[e.key] == e.value);

  @override
  int get hashCode => Object.hash(close, lineEnding, fields.length);

  String? operator [](String key) => fields[key]?.value;

  /// The kind of chart (`bar`, `line`, `pie`, `doughnut`, …); `bar` when unset.
  String get type => (this['type'] ?? 'bar').toLowerCase();
  String? get id => this['id'];

  /// Whether [key] is `true`.
  bool flag(String key) => this[key]?.toLowerCase() == 'true';

  /// Each row a series (`layout: rows`) rather than each column after the first.
  bool get rows => this['layout']?.toLowerCase() == 'rows';

  /// Edits of the fence's source setting each of [changes]' keys to its value; null takes the
  /// key's line away. A new key's line goes before the closing marker.
  List<TextEdit> set(Map<String, String?> changes) {
    final edits = <TextEdit>[];
    final added = StringBuffer();
    for (final MapEntry(:key, :value) in changes.entries) {
      final line = fields[key]?.line;
      if (line == null) {
        if (value != null) added.write('$key: $value$lineEnding');
      } else if (value == null) {
        edits.add(TextEdit(SourceRange(line.start, line.end + lineEnding.length), ''));
      } else if (value != this[key]) {
        edits.add(TextEdit(line, '$key: $value'));
      }
    }
    if (added.isNotEmpty) edits.add(TextEdit(SourceRange.at(close), added.toString()));
    return edits;
  }
}

final _setting = RegExp(r'^([A-Za-z][\w-]*)\s*:\s*(.*)$');
final _soleBlockId = RegExp(r'^\s*\^([A-Za-z0-9-]+)\s*$');

String _unquoted(String v) => v.length >= 2 && (v[0] == '"' || v[0] == "'") && v[v.length - 1] == v[0]
    ? v.substring(1, v.length - 1)
    : v;

/// A charted table among a note's blocks: the table's index, its block id line's and its
/// fence's, the id and the fence's settings.
typedef TableChartPlace = ({int table, int blockId, int fence, String id, ChartFence chart});

/// The block id [b] is only (a line `^id`), or null.
String? soleBlockId(SourceBlock b) {
  if (b.kind != BlockKind.paragraph || b.quoteLevel > 0) return null;
  return _soleBlockId.firstMatch(b.source)?.group(1);
}

/// The note's charted tables: a table outside a quote, then a line that is only its `^id`,
/// then a ```chart fence whose `id` is it, blank lines between.
List<TableChartPlace> tableCharts(List<SourceBlock> blocks) {
  int nextFilled(int i) {
    while (i < blocks.length && blocks[i].kind == BlockKind.blank) {
      i++;
    }
    return i;
  }

  final out = <TableChartPlace>[];
  for (var i = 0; i < blocks.length; i++) {
    if (blocks[i].kind != BlockKind.table || blocks[i].quoteLevel > 0) continue;
    final j = nextFilled(i + 1);
    final id = j < blocks.length ? soleBlockId(blocks[j]) : null;
    if (id == null) continue;
    final k = nextFilled(j + 1);
    final chart = k < blocks.length ? ChartFence.of(blocks[k]) : null;
    if (chart == null || chart.id != id) continue;
    out.add((table: i, blockId: j, fence: k, id: id, chart: chart));
  }
  return out;
}

/// The bar chart's fence a table gets ([chartTable]), its lines joined by [nl].
String newChartFence(String id, String nl) =>
    ['```chart', 'type: bar', 'id: $id', 'layout: columns', 'beginAtZero: true', '```'].join(nl);

/// The edit making the table at [index] of [blocks] a bar chart, [starts] each block's offset
/// in the note: its block id after it (the one it has, else [newId]'s) and the chart's fence
/// after that, blank lines between and after. Null for a table in a quote.
TextEdit? chartTable(List<SourceBlock> blocks, List<int> starts, int index, String Function() newId) {
  final table = blocks[index];
  if (table.kind != BlockKind.table || table.quoteLevel > 0) return null;
  final nl = table.source.contains('\r\n') ? '\r\n' : '\n';
  var j = index + 1;
  while (j < blocks.length && blocks[j].kind == BlockKind.blank) {
    j++;
  }
  final existing = j < blocks.length ? soleBlockId(blocks[j]) : null;
  final after = existing == null ? index : j; // the block the fence follows
  final last = blocks[after];
  final at = starts[after] + last.source.length;
  final next = after + 1 < blocks.length && blocks[after + 1].source.isNotEmpty ? blocks[after + 1] : null;
  final out = StringBuffer(last.source.endsWith('\n') ? '' : nl);
  final id = existing ?? newId();
  if (existing == null) out.write('$nl^$id$nl');
  out
    ..write(nl)
    ..write(newChartFence(id, nl))
    ..write(nl);
  if (next != null && next.kind != BlockKind.blank) out.write(nl);
  return TextEdit(SourceRange.at(at), out.toString());
}

/// The edit making a charted table ([place], among [blocks] at [starts]) a table again: its
/// fence goes, with the blank lines before it; its block id stays (a link may name it).
TextEdit unchartTable(List<SourceBlock> blocks, List<int> starts, TableChartPlace place) {
  final from = starts[place.blockId] + blocks[place.blockId].source.length;
  final fence = blocks[place.fence], to = starts[place.fence] + fence.source.length;
  final next = place.fence + 1 < blocks.length ? blocks[place.fence + 1] : null;
  // Text right under the fence stays off the id's line.
  final keep = next != null && next.kind != BlockKind.blank && fence.source.endsWith('\n');
  return TextEdit(SourceRange(from, to), keep ? (fence.source.endsWith('\r\n') ? '\r\n' : '\n') : '');
}

/// A table's numbers as its chart draws them: the labels along the axis and one series per
/// column after the first (`layout: columns`, the plugin's default) or per row (`layout: rows`).
final class ChartData {
  const ChartData(this.labels, this.series);

  final List<String> labels;
  final List<ChartSeries> series;

  /// Whether any value is a number.
  bool get hasValues => series.any((s) => s.values.any((v) => v != null));
}

final class ChartSeries {
  const ChartSeries(this.title, this.values);

  final String title;

  /// One per label; null where the cell holds no number.
  final List<double?> values;
}

/// [t]'s labels and series ([t] parsed from a block whose source is [source]): cells read as
/// their plain text, values as the first number in them ([chartNumber]).
ChartData chartData(PipeTable t, String source, {bool rows = false}) {
  String text(PipeTableRow r, int c) =>
      c < r.cells.length ? inlinePlainText(source, r.cells[c].start, r.cells[c].end).trim() : '';
  double? value(PipeTableRow r, int c) => chartNumber(text(r, c));
  if (rows) {
    return ChartData(
      [for (var c = 1; c < t.columns; c++) text(t.header, c)],
      [
        for (final r in t.rows) ChartSeries(text(r, 0), [for (var c = 1; c < t.columns; c++) value(r, c)]),
      ],
    );
  }
  return ChartData(
    [for (final r in t.rows) text(r, 0)],
    [
      for (var c = 1; c < t.columns; c++)
        ChartSeries(text(t.header, c), [for (final r in t.rows) value(r, c)]),
    ],
  );
}

final _number = RegExp(r'[-−]?\d[\d.,]*');

/// The first number in [text], read leniently: `1,234.5`, `1.234,5`, `12%`, `$5`, `3,5 kg`
/// (one comma before one, two or four-plus digits: a decimal comma). Null without one.
double? chartNumber(String text) {
  final m = _number.firstMatch(text);
  if (m == null) return null;
  var n = m[0]!.replaceAll('−', '-');
  while (n.endsWith('.') || n.endsWith(',')) {
    n = n.substring(0, n.length - 1);
  }
  final comma = n.lastIndexOf(','), dot = n.lastIndexOf('.');
  if (comma >= 0 && dot >= 0) {
    final decimal = comma > dot ? ',' : '.';
    n = n.replaceAll(decimal == ',' ? '.' : ',', '').replaceAll(decimal, '.');
  } else if (comma >= 0) {
    final parts = n.split(',');
    final thousands = parts.length > 2 || parts.last.length == 3;
    n = thousands ? n.replaceAll(',', '') : n.replaceAll(',', '.');
  } else if (dot >= 0 && n.indexOf('.') != dot) {
    n = n.replaceAll('.', ''); // 1.234.567
  }
  return double.tryParse(n);
}
