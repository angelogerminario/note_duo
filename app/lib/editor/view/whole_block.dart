import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import '../../renderers/code_highlighter.dart';
import '../../renderers/math_view.dart' show blockTex;
import '../model/editor_doc.dart';
import 'block_display.dart';
import 'block_frame.dart';
import 'editor_styles.dart';
import 'rendered_block.dart';
import 'table_chart_view.dart';
import 'table_view.dart';
import 'whole_display.dart';

/// A whole block drawn read-only as the note draws it away from the caret: a formula, a diagram, a
/// table or its [chart], code on its card, highlighted by [code]. Null: it isn't one, or it is shown as it is written.
Widget? wholeBlock(EditorBlock block, EditorStyles e, CodeHighlighter code, {ChartFence? chart}) {
  final b = block.block;
  if (b.kind == BlockKind.math) {
    final tex = blockTex(b.innerText);
    return tex == null ? null : renderedFormula(tex, e);
  }
  if (diagramSource(b) case final source? when source.trim().isNotEmpty) return renderedDiagram(source, e);
  if (b.kind == BlockKind.table) {
    final table = TableText.of(b);
    if (table == null || table.cells.isEmpty) return null;
    return chart == null
        ? TableView(table: table, styles: e)
        : TableChartView(
            data: chartData(table.table, b.source, rows: chart.rows),
            chart: chart,
            styles: e,
          );
  }
  if (b.kind != BlockKind.code) return null;
  return Builder(
    builder: (context) {
      final style = blockStyle(b, e, active: false), label = wholeLabel(b);
      return SizedBox(
        width: double.infinity,
        child: WholeBlockCard(
          styles: e,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null && label.isNotEmpty) Text(label, style: context.text.mutedXs),
              Text.rich(wholeDisplay(block, style, e, code)?.span ?? TextSpan(text: b.source, style: style)),
            ],
          ),
        ),
      );
    },
  );
}
