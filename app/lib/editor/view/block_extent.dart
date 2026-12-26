import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../renderers/diagram_sizes.dart';
import '../model/editor_doc.dart';
import 'block_display.dart';
import 'block_indent.dart';
import 'block_spacing.dart';
import 'callout_view.dart';
import 'editor_styles.dart';
import 'rendered_block.dart' show diagramSource;
import 'whole_display.dart' show isWholeComment;

/// The height a block will likely take at [width], for the blocks the lazy list hasn't laid
/// out: exact for a line that doesn't wrap, close for one that does (internal EDITOR §2, extent
/// estimation). The same estimate each time, so a restored scroll offset finds the same
/// block. [callout]: its place on callouts' cards, by quote level ([calloutCards]);
/// [indent]: where it starts; [space]: the room over it, an empty line's height; [source]: it shows
/// its source, not what it draws; [diagrams]: how high diagrams were drawn last.
double estimateBlockExtent(
  EditorBlock block,
  double width,
  EditorStyles e,
  TextScaler scaler, {
  required BlockIndent indent,
  CalloutLevels? callout,
  BlockSpace space = BlockSpace.none,
  bool source = false,
  DiagramSizes? diagrams,
}) {
  final b = block.block;
  final style = space.styleOf(blockStyle(b, e, active: false));
  final line = e.lineHeight(style, scaler);
  // The room over it, then per quote level: a card's padding and margins, or a bar's indent.
  var card = space.above, quotes = 0.0;
  for (var level = 1; level <= b.quoteLevel; level++) {
    if (callout?[level] case final c?) {
      card += e.calloutPadding(c).vertical + (c.top ? e.cardSpace : 0) + (c.bottom ? e.cardSpace : 0);
      quotes += e.calloutPadding(c).horizontal;
    } else {
      quotes += e.quoteIndent;
    }
  }
  if (b.kind == BlockKind.rule) return line + card;
  if (isWholeComment(b)) return e.lineHeight(e.comment, scaler) + e.cardSpace * 2 + card;
  // The properties fold into a row of chips.
  if (b.kind == BlockKind.frontmatter && !source) {
    return EditorStyles.fingerTarget + e.cardSpace * 2 + card;
  }
  final size = scaler.scale(style.fontSize ?? 14);
  final start = indent.outer + indent.inside + indent.gutter + quotes;
  if (diagrams != null && !source) {
    if (diagramSource(b) case final drawn?) {
      return diagrams.heightIn(drawn, width - start) + e.cardSpace * 2 + card;
    }
  }
  final columns = ((width - start) / (size * 0.5)).floor().clamp(1, 1 << 20);
  var lines = 0;
  for (final text in block.fieldText.split('\n')) {
    lines += text.isEmpty ? 1 : (text.length + columns - 1) ~/ columns;
  }
  final text = lines * line + card + space.inner;
  if (b.kind == BlockKind.heading) return text + e.headingBottom;
  if (b.kind.isWhole) return text + e.cardSpace * 2 + e.gap * 2; // the card's margin and padding
  return text;
}

/// Tells [onLayout] the height its child was laid out at, and the width it had.
class ReportExtent extends SingleChildRenderObjectWidget {
  const ReportExtent({super.key, required this.onLayout, super.child});

  final void Function(double width, double height) onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderReportExtent(onLayout);

  @override
  void updateRenderObject(BuildContext context, RenderReportExtent renderObject) {
    renderObject.onLayout = onLayout;
  }
}

class RenderReportExtent extends RenderProxyBox {
  RenderReportExtent(this.onLayout);

  void Function(double width, double height) onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout(constraints.maxWidth, size.height);
  }
}
