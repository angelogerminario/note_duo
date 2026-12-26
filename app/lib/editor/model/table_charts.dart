import 'package:obsidian_md/obsidian_md.dart';

import 'editor_doc.dart';
import 'keyboard_rules.dart';

// Tables drawn as charts in the open note (internal 1119; FILE_FORMATS.md, "Charts from
// tables"): found once per version of its blocks, made, changed and taken away as slices of
// its text, the selection kept on its text.

final _found = Expando<Map<int, TableChartPlace>>('table charts');

extension TableCharts on EditorDoc {
  /// The note's charted tables, by their table block's id.
  Map<int, TableChartPlace> get charts => _found[blocks] ??= {
    for (final c in tableCharts([for (final b in blocks) b.block])) blocks[c.table].id: c,
  };

  /// Whether table block [b] can be made a chart: a grid of two columns outside a quote, not
  /// one already.
  bool canChart(EditorBlock b) =>
      b.block.quoteLevel == 0 && tableOf(b)?.table.columns == 2 && !charts.containsKey(b.id);

  List<int> get _starts => [for (final b in blocks) b.start];

  /// Table block [id] made a bar chart: its block id (its own, else [newId]'s) and the fence
  /// after it.
  DocEdit? chartEdit(int id, String Function() newId) {
    final i = indexOf(id);
    if (i < 0 || !canChart(blocks[i])) return null;
    final edit = chartTable([for (final b in blocks) b.block], _starts, i, newId);
    return edit == null ? null : sliceEdit(this, [edit]);
  }

  /// Chart [id]'s fence with [settings] set (null takes a key away).
  DocEdit? chartSettingsEdit(int id, Map<String, String?> settings) {
    final c = charts[id];
    if (c == null) return null;
    final start = blocks[c.fence].start;
    return sliceEdit(this, [
      for (final e in c.chart.set(settings)) TextEdit(e.range.shift(start), e.replacement),
    ]);
  }

  /// Chart [id] taken away: its fence goes, the table and its id stay.
  DocEdit? unchartEdit(int id) {
    final c = charts[id];
    if (c == null) return null;
    return sliceEdit(this, [
      unchartTable([for (final b in blocks) b.block], _starts, c),
    ]);
  }

  /// Where the caret goes into chart [id]'s table: its first value (else its first cell).
  int? chartCaret(int id) {
    final i = indexOf(id);
    final t = i < 0 ? null : tableOf(blocks[i]);
    if (t == null) return null;
    final c = t.cell(1, 1) ?? t.cells.first;
    return blocks[i].start + c.text.end;
  }

  /// The blocks a chart draws in its table's place (its id and fence, the blank lines
  /// between), by index: hidden while the caret ([head], a block index; -1: none) isn't in
  /// them.
  Set<int> underCharts(int head) => {
    for (final c in charts.values)
      if (head <= c.table || head > c.fence)
        for (var i = c.table + 1; i <= c.fence; i++) i,
  };
}
