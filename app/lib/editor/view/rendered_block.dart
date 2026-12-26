import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../renderers/formula_block.dart';
import '../../renderers/math_view.dart';
import '../../renderers/mermaid_view.dart';
import 'editor_styles.dart';

// The blocks drawn as something else than their text: a formula, a diagram. Outside the caret
// they are drawn instead of their source; the caret's block (outside source mode) draws them
// under its source (internal EDITOR §6), its embeds' cards too, so the block never shrinks when the
// caret comes in (the floating cursor flipped in and out of a diagram).

/// A closed ```mermaid fence's diagram: the lines between its markers; null for any other block.
String? diagramSource(SourceBlock b) {
  if (b.kind != BlockKind.code || !b.isFenced || !b.closed || b.language?.toLowerCase() != 'mermaid') {
    return null;
  }
  final lines = b.innerLines();
  return [for (final r in lines.sublist(1, lines.length - 1)) r.of(b.source)].join('\n');
}

/// A math block rendered, centred; one too wide for the page opens large ([FormulaBlock]), [onEdit]
/// its way to the source. [live]: under its source, edited: shrunk to fit, a broken one with the
/// parser's message.
Widget renderedFormula(String tex, EditorStyles e, {bool live = false, VoidCallback? onEdit}) {
  final fallback = e.mono.copyWith(color: e.dim);
  return Padding(
    padding: EdgeInsets.symmetric(vertical: e.cardSpace),
    child: live
        ? Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: MathView(tex: tex, display: true, live: true, style: e.body, fallback: fallback),
            ),
          )
        : FormulaBlock(tex: tex, style: e.body, fallback: fallback, onEdit: onEdit),
  );
}

/// A diagram rendered. [live]: under its source, edited (redrawn a moment after typing, the
/// last picture kept meanwhile). [onEdit]: a mistake's way to its source.
Widget renderedDiagram(String source, EditorStyles e, {bool live = false, VoidCallback? onEdit}) => Padding(
  padding: EdgeInsets.symmetric(vertical: e.cardSpace),
  child: MermaidView(source: source, mono: e.mono, live: live, onEdit: onEdit),
);

/// [child] (the caret's block, its source) with what it draws under it: its [formula], its
/// [diagram] or its embeds' [cards]; [child] alone without any.
Widget withPreview(
  Widget child,
  EditorStyles e, {
  String? formula,
  String? diagram,
  List<Widget> cards = const [],
}) {
  final under = switch ((formula, diagram)) {
    (final tex?, _) => renderedFormula(tex, e, live: true),
    (_, final source?) when source.trim().isNotEmpty => renderedDiagram(source, e, live: true),
    _ when cards.isNotEmpty => Padding(
      padding: EdgeInsets.only(top: e.gap / 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: cards),
    ),
    _ => null,
  };
  if (under == null) return child;
  return Column(
    key: const ValueKey('block-preview'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [child, under],
  );
}
