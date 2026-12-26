import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show BlockKind, TableChartPlace;
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../renderers/diagram_sizes.dart';
import '../document/text_buffer.dart';
import '../model/doc_link_refs.dart';
import '../model/editor_doc.dart';
import '../model/list_places.dart';
import '../model/table_charts.dart';
import '../model/text_sel.dart';
import 'block_display.dart';
import 'block_extent.dart';
import 'block_indent.dart';
import 'block_line.dart';
import 'block_spacing.dart';
import 'callout_view.dart';
import 'incoming_tint.dart';

/// The note's blocks as one lazy list (internal EDITOR §2): only those near the screen are built,
/// each keyed by its block id so an edit rebuilds the blocks it changed. The others are
/// estimated from the heights measured last ([TextBuffer.extents]), else from their text.
class BlockSliver extends ConsumerStatefulWidget {
  const BlockSliver({
    super.key,
    required this.document,
    required this.list,
    required this.host,
    required this.focused,
    required this.ghostCaret,
    this.composing,
    this.startLink,
    this.endLink,
    this.source = false,
    this.tint = kAlwaysDismissedAnimation,
    this.found,
  });

  final TextBuffer document;
  final ListController list;
  final LineHost host;

  /// Whether the editor has focus: the caret's block shows its source.
  final bool focused;

  /// The floating cursor is out: the real caret is drawn dim.
  final bool ghostCaret;

  /// What the IME is composing, in note offsets.
  final TextSel? composing;

  /// Where the selection handles follow the selection's ends (on their blocks).
  final LayerLink? startLink, endLink;

  /// Source mode: every block shows its source, as the caret's does; nothing is folded.
  final bool source;

  /// The fade of text just come from elsewhere, on the blocks holding it ([TextBuffer.incoming]).
  final Animation<double> tint;

  /// A block's matches of the page's find ([BlockFound]); null: no find.
  final BlockFound? Function(EditorBlock block)? found;

  @override
  ConsumerState<BlockSliver> createState() => BlockSliverState();
}

class BlockSliverState extends ConsumerState<BlockSliver> {
  /// The lines last built, by block: one that would draw the same is given again as it is, and Flutter
  /// leaves it alone. So a caret move builds the lines it leaves and comes to, a key its own.
  final _lines = <int, BlockLine>{};

  /// Lines kept at most: a few screens.
  static const _most = 256;

  BlockLine _kept(BlockLine line) {
    final id = line.block.id;
    if (_lines[id] case final last? when line.sameAs(last)) return last;
    return _lines[id] = line;
  }

  /// Builds every line again: nothing must look another way after it.
  @visibleForTesting
  void rebuildAll() => setState(_lines.clear);

  @override
  Widget build(BuildContext context) {
    final BlockSliver(
      :document,
      :list,
      :host,
      :focused,
      :ghostCaret,
      :composing,
      :startLink,
      :endLink,
      :source,
      :tint,
      :found,
    ) = widget;
    if (_lines.length > _most) _lines.clear();
    final doc = document.doc;
    final blocks = doc.blocks;
    final s = doc.selection;
    final headIndex = focused ? doc.blockIndexAt(s.head) : -1;
    final indexById = doc.indexById;
    final showCaret = focused && host.canEdit && s.isCollapsed;
    final startId = s.isCollapsed ? null : doc.blockAt(s.start).id;
    final endId = doc.blockAt(s.end).id; // the caret's too (the slash menu follows it)
    final scaler = MediaQuery.textScalerOf(context);
    final e = host.styles, look = host.look;
    final gutters = ListGutters(e, scaler);
    final places = doc.listPlaces;
    BlockIndent indent(int i) => gutters.of(blocks[i].block, places[i]);
    final extents = document.extents..prune(indexById.keys, blocks.length);
    final incoming = document.incoming;
    final folded = source ? const <int>{} : host.folds.hidden(blocks, headIndex);
    final cards = calloutCards(blocks, hidden: folded);
    // A chart is drawn in its table's place; its id and fence show only with the caret in them.
    final charts = source ? const <int, TableChartPlace>{} : doc.charts;
    final hidden = charts.isEmpty ? folded : {...folded, ...doc.underCharts(headIndex)};
    final diagrams = ref.watch(diagramSizesProvider);
    final spacing = BlockSpacing(blocks, e, scaler, hidden: hidden, cards: cards);
    return SuperSliverList(
      listController: list,
      // Measured heights where known, else estimates that match them for unwrapped lines.
      extentEstimation: (i, width) => i == null
          ? 0
          : i >= blocks.length
          ? e.lineHeight(e.body, scaler)
          : hidden.contains(i)
          ? 0
          : extents.of(blocks[i].id, width) ??
                estimateBlockExtent(
                  blocks[i],
                  width,
                  e,
                  scaler,
                  indent: indent(i),
                  callout: cards[i],
                  space: spacing.of(i),
                  source: source || i == headIndex,
                  diagrams: diagrams,
                ),
      delegate: SliverChildBuilderDelegate(
        (context, i) {
          final b = blocks[i];
          if (hidden.contains(i)) return SizedBox.shrink(key: ValueKey<int>(b.id));
          // A table stays a grid with the caret in it, the caret going through its cells
          // (internal EDITOR §6), unless its Markdown was asked for.
          final grid = source ? null : doc.tableOf(b);
          final here = i == headIndex;
          final active = here && grid == null;
          final c = composing;
          final arrived = incoming.any((r) => r.start < b.end && r.end > b.start);
          return IncomingTint(
            key: ValueKey<int>(b.id),
            tint: arrived ? tint : kAlwaysDismissedAnimation,
            child: _kept(
              BlockLine(
                block: b,
                active: active || source,
                grid: grid,
                chart: grid == null ? null : charts[b.id]?.chart,
                chartable: grid != null && host.canEdit && doc.canChart(b),
                head: here && grid != null ? s.head - b.contentStart : null,
                preview: active && !source,
                selection: s.isCollapsed ? null : fieldRangeIn(b, s.start, s.end),
                caret: here && showCaret ? s.head - b.contentStart : null,
                ghostCaret: ghostCaret,
                composing: here && c != null ? fieldRangeIn(b, c.start, c.end) : null,
                host: host,
                indent: indent(i),
                space: spacing.of(i),
                startLink: b.id == startId ? startLink : null,
                endLink: b.id == endId ? endLink : null,
                folded: source ? null : host.folds.folded(b),
                propertiesOpen: b.kind == BlockKind.frontmatter && host.folds.propertiesOpen,
                callout: cards[i],
                found: found?.call(b),
                refs: doc.linkRefs,
                footnotes: doc.footnotes,
                look: look,
              ),
            ),
          );
        },
        childCount: blocks.length,
        findChildIndexCallback: (key) => indexById[(key as ValueKey<int>).value],
      ),
    );
  }
}
