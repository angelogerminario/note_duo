import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/text_marks.dart';
import '../../renderers/code_highlighter.dart';
import '../model/editor_doc.dart';
import 'block_display.dart';
import 'editor_styles.dart';
import 'inline_display.dart' show EmbedBuilder;
import 'whole_block.dart';
import 'whole_display.dart' show isWholeComment;

/// A note's first blocks drawn as the editor draws them away from the caret, read-only: a link's
/// preview, an embedded note. Its properties and comments aren't shown. Whole blocks (code, formulas,
/// diagrams, tables) show their source unless [whole]; embeds inside stay links unless [embed] draws
/// them. [weight] is its paragraphs'; [centered] centres a text of paragraphs only (a list or code stays
/// at the start).
class NoteBlocksView extends StatelessWidget {
  const NoteBlocksView({
    super.key,
    required this.text,
    this.maxBlocks = 40,
    this.embed,
    this.whole,
    this.weight,
    this.centered = false,
  });

  final String text;

  /// Blocks drawn at most: a preview, not the note.
  final int maxBlocks;

  /// Draws an embed; one it gives null for stays a link, as they all do without it.
  final EmbedBuilder? embed;

  /// Draws whole blocks as the note draws them, this highlighting their code.
  final CodeHighlighter? whole;

  final FontWeight? weight;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final e = EditorStyles.of(context);
    final blocks = splitBlocks(text);
    final refs = LinkRefs.of(blocks);
    final notes = Footnotes.of(blocks, refs);
    final charts = whole == null ? const <TableChartPlace>[] : tableCharts(blocks);
    final charted = {for (final c in charts) c.table: c.chart};
    final under = {
      for (final c in charts)
        for (var i = c.table + 1; i <= c.fence; i++) i,
    };
    final drawn = [..._blocks(blocks, under)];
    final middle = centered && drawn.every((b) => b.block.kind == BlockKind.paragraph);
    return Column(
      crossAxisAlignment: middle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        for (final b in drawn)
          (whole == null ? null : wholeBlock(b, e, whole!, chart: charted[b.id])) ??
              _block(b, e, refs, notes, MediaQuery.textScalerOf(context), middle: middle),
      ],
    );
  }

  /// Those drawn, but the ones [under] a chart (its fence).
  Iterable<EditorBlock> _blocks(List<SourceBlock> blocks, Set<int> under) sync* {
    var start = 0, shown = 0;
    for (final (i, b) in blocks.indexed) {
      final at = start;
      start += b.source.length;
      if (b.kind case BlockKind.blank || BlockKind.frontmatter) continue;
      if (isWholeComment(b) || under.contains(i)) continue;
      if (shown++ == maxBlocks) return;
      yield EditorBlock(i, b, at);
    }
  }

  Widget _block(
    EditorBlock block,
    EditorStyles e,
    LinkRefs refs,
    Footnotes notes,
    TextScaler scaler, {
    required bool middle,
  }) {
    final b = block.block;
    final plain = blockStyle(b, e, active: false);
    final style = b.kind == BlockKind.paragraph && weight != null
        ? plain.copyWith(fontWeight: weight)
        : plain;
    if (b.kind.isWhole) return Text(b.source.trimRight(), style: e.mono);
    if (b.kind == BlockKind.rule) return ThematicBreak(styles: e, height: e.gap * 2);
    final shown = blockDisplay(
      block,
      style,
      e,
      active: false,
      refs: refs,
      embed: embed,
      footnotes: notes,
      scaler: scaler,
    );
    final prefix = switch (b.kind) {
      BlockKind.bullet => '•  ',
      BlockKind.task => b.taskState == ' ' ? '☐  ' : '☑  ',
      BlockKind.ordered || BlockKind.quote => '${b.source.substring(0, b.prefixLength).trim()}  ',
      BlockKind.footnote => '${notes[b.label!]?.number ?? b.label}  ',
      _ => '',
    };
    return Padding(
      padding: EdgeInsets.only(top: b.kind == BlockKind.heading ? e.headingTop(b.headingLevel) : 0),
      child: MarkedText(
        marks: [for (final m in shown.marks) m.shifted(prefix.length)],
        looks: e.marks,
        child: Text.rich(
          TextSpan(
            children: [
              if (prefix.isNotEmpty)
                TextSpan(
                  text: prefix,
                  style: style.copyWith(color: e.dim),
                ),
              shown.span,
            ],
          ),
          textAlign: middle ? TextAlign.center : null,
        ),
      ),
    );
  }
}
