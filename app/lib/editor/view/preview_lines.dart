import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../renderers/code_highlighter.dart';
import '../model/doc_link_refs.dart';
import '../model/editor_doc.dart';
import '../model/editor_link.dart';
import '../model/list_places.dart';
import '../model/table_charts.dart';
import 'block_indent.dart';
import 'block_line.dart';
import 'block_spacing.dart';
import 'callout_view.dart';
import 'editor_styles.dart';
import 'inline_display.dart' show EmbedBuilder;
import 'whole_display.dart' show isWholeComment;

/// A note's first blocks as the editor itself draws them with no caret in them ([BlockLine]: tables,
/// charts, code, formulas, diagrams, callouts, checkboxes), all built at once and only to look at.
/// Its properties and comments aren't shown. [embed] draws the embeds it knows; the others stay links.
class PreviewLines extends ConsumerStatefulWidget {
  const PreviewLines({super.key, required this.text, required this.embed, this.maxBlocks = 40});

  final String text;
  final EmbedBuilder embed;

  /// Blocks drawn at most, the empty lines too.
  final int maxBlocks;

  @override
  ConsumerState<PreviewLines> createState() => _PreviewLinesState();
}

class _PreviewLinesState extends ConsumerState<PreviewLines> {
  late EditorDoc _doc = EditorDoc(widget.text);
  late final _LookHost _host;

  @override
  void initState() {
    super.initState();
    _host = _LookHost(ref.read(codeHighlighterProvider), (node) => widget.embed(node));
  }

  @override
  void didUpdateWidget(PreviewLines old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _doc = EditorDoc(widget.text);
  }

  @override
  void dispose() {
    _host.caretVisible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = _host.styles = EditorStyles.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final blocks = _doc.blocks, places = _doc.listPlaces, charts = _doc.charts;
    final gutters = ListGutters(e, scaler);
    final folded = _host.folds.hidden(blocks, -1);
    final cards = calloutCards(blocks, hidden: folded);
    final hidden = {
      ...folded,
      ..._doc.underCharts(-1),
      for (final (i, b) in blocks.indexed)
        if (b.kind == BlockKind.frontmatter || isWholeComment(b.block)) i,
    };
    final spacing = BlockSpacing(blocks, e, scaler, hidden: hidden, cards: cards);
    final shown = [
      for (var i = 0; i < blocks.length; i++)
        if (!hidden.contains(i)) i,
    ].skipWhile((i) => blocks[i].kind == BlockKind.blank).take(widget.maxBlocks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in shown)
          BlockLine(
            key: ValueKey(blocks[i].id),
            block: blocks[i],
            active: false,
            selection: null,
            composing: null,
            host: _host,
            grid: _doc.tableOf(blocks[i]),
            chart: charts[blocks[i].id]?.chart,
            indent: gutters.of(blocks[i].block, places[i]),
            space: spacing.of(i),
            folded: _host.folds.folded(blocks[i]),
            callout: cards[i],
            refs: _doc.linkRefs,
            footnotes: _doc.footnotes,
          ),
      ],
    );
  }
}

/// A note only looked at: nothing in it changes, and nothing asks where its lines are.
class _LookHost implements LineHost {
  _LookHost(this.highlighter, this._embed);

  final EmbedBuilder _embed;

  @override
  late EditorStyles styles;
  @override
  final CodeHighlighter highlighter;
  @override
  final folds = CalloutFolds();
  @override
  final ValueNotifier<bool> caretVisible = ValueNotifier(false);

  @override
  Object get look => styles;
  @override
  EditorBlock blockNow(EditorBlock drawn) => drawn;

  @override
  bool get canEdit => false;
  @override
  Widget? embedOf(InlineNode node) => _embed(node);
  @override
  bool isMissing(LinkTarget target) => false;

  @override
  void register(int id, BlockLineState state) {}
  @override
  void unregister(int id, BlockLineState state) {}
  @override
  BlockLineState? line(int id) => null;
  @override
  void laidOut(int id, double width, double height) {}

  @override
  void setTaskState(int id, String state) {}
  @override
  void setCheckbox(Property property, bool value) {}
  @override
  void editTable(int id, List<TextEdit> edits, {int? Function(TableText after)? caret}) {}
  @override
  void editTableSource(int id, int offset) {}
  @override
  void editBlock(int id) {}
  @override
  void showElementMenu(int id, Rect at) {}
  @override
  void chartTable(int id) {}
  @override
  void setChart(int id, Map<String, String?> settings) {}
  @override
  void unchartTable(int id) {}
  @override
  void showChart(int id) {}
  @override
  void editChartTable(int id) {}
}
