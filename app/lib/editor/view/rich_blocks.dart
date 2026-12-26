import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../renderers/code_highlighter.dart';
import '../document/text_buffer.dart';
import '../model/editor_link.dart';
import '../model/keyboard_rules.dart';
import '../model/table_charts.dart';
import '../model/table_input.dart';
import '../model/text_sel.dart';
import 'block_hits.dart';
import 'block_line.dart';
import 'callout_view.dart';
import 'editor_gestures.dart';
import 'embed_view.dart';
import 'note_editor.dart';
import 'properties_view.dart';

/// The editor's side of rich blocks (internal EDITOR §6): the code highlighter and the session's
/// callout folds, a tap on a chevron folding or unfolding its callout, a property's checkbox
/// setting its value in the YAML, embeds loaded through the link host and kept while it lives.
mixin RichBlocks on State<NoteEditor> implements LineHost, GestureHost {
  @override
  final highlighter = CodeHighlighter();

  @override
  final folds = CalloutFolds();

  Iterable<BlockLineState> get lineViews;

  TextBuffer get document;

  void edited();

  /// The focus leaves the editor (the keyboard goes).
  void keyboardClosed();

  final embeds = EmbedCache();

  @override
  Widget? embedOf(InlineNode node) {
    final host = widget.links;
    final target = linkTargetOf(node);
    if (host == null || target == null) return null;
    return EmbedView(
      target: target,
      host: host,
      cache: embeds,
      highlighter: highlighter,
      size: node.target?.alias,
    );
  }

  @override
  int? foldAt(Offset global) => foldAmong(lineViews, global);

  @override
  void toggleFold(int id) => setState(() => folds.toggle(doc.blocks[doc.indexOf(id)]));

  // MARK: Grid tables (internal EDITOR §6)

  @override
  void editTable(int id, List<TextEdit> edits, {int? Function(TableText after)? caret}) {
    final i = doc.indexOf(id);
    if (i < 0) return;
    final start = doc.blocks[i].start;
    final edit = sliceEdit(doc, [for (final e in edits) TextEdit(e.range.shift(start), e.replacement)]);
    if (edit != null) document.apply(edit);
    final j = doc.indexOf(id);
    final t = j < 0 || caret == null ? null : doc.tableOf(doc.blocks[j]);
    final at = t == null ? null : caret!(t);
    if (at == null) return;
    focus();
    select(TextSel.collapsed(doc.blocks[j].start + at));
  }

  @override
  void editTableSource(int id, int offset) {
    final i = doc.indexOf(id);
    if (i < 0) return;
    setState(() => doc.rawTable = id);
    focus();
    select(TextSel.collapsed(doc.blocks[i].start + offset));
  }

  @override
  void editBlock(int id) {
    final i = doc.indexOf(id);
    if (i < 0) return;
    final b = doc.blocks[i];
    final open = RegExp(r'^\s*(?:\$\$\s*|[^\n]*\n)').firstMatch(b.fieldText)?.end ?? 0;
    focus();
    select(TextSel.collapsed(b.contentStart + open));
  }

  /// The caret moved: Edit as Markdown ends as it leaves its table.
  void rawTableLeft() {
    final raw = doc.rawTable;
    if (raw != null && doc.blockAt(doc.selection.head).id != raw) doc.rawTable = null;
  }

  /// The caret out of table block [id], after it ([forward]) or before it ([leaveEdit]).
  /// [join]: one undo step with the last change (Return on an empty last row).
  void leaveTable(int id, {required bool forward, bool join = false}) {
    final i = doc.indexOf(id);
    if (i < 0) return;
    focus();
    document.apply(leaveEdit(doc, i, forward: forward), join: join);
    edited();
  }

  // MARK: Charts from tables (internal 1119)

  @override
  void chartTable(int id) {
    final edit = doc.chartEdit(id, () {
      var id = randomBlockId();
      while (doc.text.contains('^$id')) {
        id = randomBlockId();
      }
      return id;
    });
    if (edit == null) return;
    document.apply(edit);
    keyboardClosed(); // the table becomes its chart: the caret out of it
  }

  @override
  void setChart(int id, Map<String, String?> settings) {
    final edit = doc.chartSettingsEdit(id, settings);
    if (edit != null && !edit.isNoop) document.apply(edit);
  }

  @override
  void unchartTable(int id) {
    final edit = doc.unchartEdit(id);
    if (edit != null) document.apply(edit);
  }

  @override
  void showChart(int id) => keyboardClosed();

  @override
  void editChartTable(int id) {
    final at = doc.chartCaret(id);
    if (at == null) return;
    focus();
    select(TextSel.collapsed(at));
  }

  @override
  void setCheckbox(Property property, bool value) {
    final edit = checkboxEdit(doc.text, property, value);
    if (edit == null) return;
    final shift = edit.insert.length - (edit.to - edit.from);
    int moved(int o) => o >= edit.to ? o + shift : o;
    final s = doc.selection;
    document.apply(DocEdit(edit.from, edit.to, edit.insert, TextSel(moved(s.anchor), moved(s.head))));
  }
}
