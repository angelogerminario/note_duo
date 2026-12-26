import 'package:duo_ui/duo_ui.dart' show FBuildContext, FLucideIcons;
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/callouts.dart';
import 'block_indent.dart';
import 'block_spacing.dart';
import 'callout_view.dart';
import 'editor_styles.dart';

/// What surrounds a block's text: its indent and gutter (a list item's marker, a task's
/// checkbox), a heading's space above, per quote level a bar or a callout's card ([callout]:
/// its slices), and the anchors the selection handles follow.
class BlockFrame extends StatelessWidget {
  const BlockFrame({
    super.key,
    required this.block,
    required this.styles,
    required this.child,
    required this.indent,
    this.space = BlockSpace.none,
    this.gutter,
    this.startLink,
    this.endLink,
    this.callout,
    this.more,
  });

  final SourceBlock block;
  final EditorStyles styles;
  final Widget child;

  /// Where the block starts ([ListGutters]).
  final BlockIndent indent;

  /// The room over it ([BlockSpacing]).
  final BlockSpace space;
  final Widget? gutter;
  final LayerLink? startLink, endLink;

  /// The block's place on callouts' cards, by quote level ([calloutCards]); null outside one.
  final CalloutLevels? callout;

  /// The ⋯ of the callout this block is the header of (`ElementButton`).
  final Widget? more;

  @override
  Widget build(BuildContext context) {
    final e = styles;
    Widget row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (indent.inside > 0) SizedBox(width: indent.inside),
        ?gutter,
        Expanded(child: child),
      ],
    );
    final heading = block.kind == BlockKind.heading;
    if (heading || space.inner > 0) {
      row = Padding(
        padding: EdgeInsets.only(top: space.inner, bottom: heading ? e.headingBottom : 0),
        child: row,
      );
    }
    // Each quote level, from the innermost out: a callout card's slice, or a bar.
    for (var level = block.quoteLevel; level >= 1; level--) {
      row = switch (callout?[level]) {
        final edges? => CalloutSlice(
          styles: e,
          edges: edges,
          more: level == block.quoteLevel ? more : null,
          child: row,
        ),
        null => QuoteBar(styles: e, child: row),
      };
    }
    // A quote inside a list item starts at the item's text.
    if (indent.outer > 0) {
      row = Padding(
        padding: EdgeInsets.only(left: indent.outer),
        child: row,
      );
    }
    if (space.above > 0) {
      row = Padding(
        padding: EdgeInsets.only(top: space.above),
        child: row,
      );
    }
    if (endLink case final link?) row = CompositedTransformTarget(link: link, child: row);
    if (startLink case final link?) row = CompositedTransformTarget(link: link, child: row);
    return row;
  }
}

/// One quote level: a bar on the left.
class QuoteBar extends StatelessWidget {
  const QuoteBar({super.key, required this.styles, required this.child});

  final EditorStyles styles;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.only(left: styles.quoteIndent),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(color: styles.quoteBar, width: styles.quoteBarWidth),
      ),
    ),
    child: child,
  );
}

/// A block's slice of its callout's card, forui's alert shape tinted with the callout type's
/// colour (internal DESIGN §6, Callouts):
/// the colour at a tenth over the page, its border at a quarter, as Obsidian's. The card's
/// shape is drawn whole, taller than the slice where the card goes on above or below, and
/// clipped to it, so the slices join into one card.
class CalloutSlice extends StatelessWidget {
  const CalloutSlice({super.key, required this.styles, required this.edges, this.more, required this.child});

  final EditorStyles styles;
  final CalloutEdges edges;

  /// Its ⋯, at the card's top right.
  final Widget? more;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final alert = context.theme.alertStyles.primary;
    final color = calloutStyle(edges.type, styles.named).color;
    final dark = context.theme.colors.brightness == Brightness.dark;
    final base = alert.decoration;
    final decoration = BoxDecoration(
      color: color.withValues(alpha: dark ? 0.13 : 0.09),
      border: Border.all(color: color.withValues(alpha: dark ? 0.35 : 0.28)),
      borderRadius: base is BoxDecoration ? base.borderRadius : context.theme.style.borderRadius.md,
    );
    // Past the slice by more than the corner, so a middle slice shows straight sides.
    final beyond = styles.gap * 4;
    return Padding(
      padding: EdgeInsets.only(
        top: edges.top ? styles.cardSpace : 0,
        bottom: edges.bottom ? styles.cardSpace : 0,
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            top: edges.top ? 0 : -beyond,
            bottom: edges.bottom ? 0 : -beyond,
            child: DecoratedBox(decoration: decoration),
          ),
          Padding(padding: styles.calloutPadding(edges), child: child),
          ?more,
        ],
      ),
    );
  }
}

/// A comment away from the caret: a crossed-out eye before its words ([child], one line). A tap
/// opens it, as any block.
class CommentLine extends StatelessWidget {
  const CommentLine({super.key, required this.styles, required this.child});

  final EditorStyles styles;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: styles.cardSpace),
    child: Row(
      spacing: styles.gap * 0.75,
      children: [
        Icon(FLucideIcons.eyeOff, size: styles.comment.fontSize, color: styles.dim, semanticLabel: 'Comment'),
        Expanded(child: child),
      ],
    ),
  );
}

/// A whole block (code, math, a table, properties, a comment being edited) as its source on a card.
class WholeBlockCard extends StatelessWidget {
  const WholeBlockCard({super.key, required this.styles, this.more, required this.child});

  final EditorStyles styles;

  /// Its ⋯, at the card's top right.
  final Widget? more;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gap = styles.gap;
    final text = Padding(
      padding: EdgeInsets.symmetric(horizontal: gap * 1.25, vertical: gap),
      child: child,
    );
    return Container(
      width: more == null ? null : double.infinity,
      margin: EdgeInsets.symmetric(vertical: styles.cardSpace),
      decoration: BoxDecoration(
        color: styles.codeBackground,
        borderRadius: BorderRadius.circular(styles.radius),
      ),
      child: more == null ? text : Stack(fit: StackFit.passthrough, children: [text, more!]),
    );
  }
}
