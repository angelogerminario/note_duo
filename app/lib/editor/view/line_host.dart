import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../renderers/code_highlighter.dart';
import '../model/editor_doc.dart';
import '../model/editor_link.dart';
import 'block_gutter.dart';
import 'block_line.dart' show BlockLineState;
import 'callout_view.dart';
import 'table_chart_view.dart';
import 'table_view.dart';

/// What a block needs from the editor.
abstract interface class LineHost implements GutterHost {
  ValueListenable<bool> get caretVisible;

  /// All that a line asks its host for as it is built (the styles, which links are missing…), by
  /// value: while it is the same, an unchanged line isn't built again (`BlockLine.sameAs`).
  Object get look;

  /// [drawn] where it is in the note now: a line that isn't built again keeps the block it was built
  /// with, whose start is from then.
  EditorBlock blockNow(EditorBlock drawn);

  void register(int id, BlockLineState state);
  void unregister(int id, BlockLineState state);

  /// The line block [id] is drawn by; null while it isn't built.
  BlockLineState? line(int id);

  /// Block [id] was laid out [height] high at [width].
  void laidOut(int id, double width, double height);

  /// Highlights code blocks (one per editor, cached).
  CodeHighlighter get highlighter;

  /// The callouts folded in this session.
  CalloutFolds get folds;

  /// Sets a checkbox property of the note (its frontmatter) to [value].
  void setCheckbox(Property property, bool value);

  /// Applies [edits] (ranges in table block [id]'s source) to the note: its rows and columns
  /// changed. With [caret], the caret then goes where it says in the table after them, the
  /// editor focused.
  void editTable(int id, List<TextEdit> edits, {int? Function(TableText after)? caret});

  /// Focuses the editor with the caret at [offset] in table block [id]'s source, its
  /// Markdown shown until the caret leaves it (Edit as Markdown).
  void editTableSource(int id, int offset);

  /// Focuses the editor with the caret in block [id]'s source, past its opening fence or `$$`.
  void editBlock(int id);

  /// Opens the menu of the element drawn for block [id] (its ⋯), by [at] (global).
  void showElementMenu(int id, Rect at);

  /// Whether nothing in the vault answers to [target] (a wikilink's note not written yet).
  bool isMissing(LinkTarget target);

  /// The widget an embed is drawn as; null keeps it a link (no link host).
  Widget? embedOf(InlineNode node);

  /// Table block [id] made a chart (internal 1119), shown with the caret out of the table.
  void chartTable(int id);

  /// Chart [id]'s fence with [settings] set (a key → its value; null takes the key away).
  void setChart(int id, Map<String, String?> settings);

  /// Chart [id] taken away: its table again.
  void unchartTable(int id);

  /// Chart [id] drawn again: the caret leaves its table (the keyboard goes).
  void showChart(int id);

  /// The caret into chart [id]'s table, at its first value.
  void editChartTable(int id);
}

/// A grid table's changes, through the editor.
final class LineTableHost implements TableHost {
  const LineTableHost(this.host, this.block, {required this.charted});

  final LineHost host;
  final EditorBlock block;
  final bool charted;

  @override
  void chart() => charted ? host.showChart(block.id) : host.chartTable(block.id);

  @override
  void editTable(List<TextEdit> edits, {int? Function(TableText after)? caret}) =>
      host.editTable(block.id, edits, caret: caret);

  @override
  void editTableSource(int offset) => host.editTableSource(block.id, offset);
}

/// A chart's menu, through the editor.
final class LineChartHost implements ChartCommands {
  const LineChartHost(this.host, this.id);

  final LineHost host;
  final int id;

  @override
  void setChart(Map<String, String?> settings) => host.setChart(id, settings);

  @override
  void editTable() => host.editChartTable(id);

  @override
  void removeChart() => host.unchartTable(id);
}
