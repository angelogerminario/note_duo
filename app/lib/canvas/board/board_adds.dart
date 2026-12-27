import 'dart:math' as math;

import 'package:json_canvas/json_canvas.dart';

// New nodes for the toolbar and a double tap (CANVAS.md §2–3), in canvas points: centered
// where asked, the top-left corner on the grid, sizes from `CanvasMetrics`.

double _onGrid(double v) => (v / CanvasMetrics.grid).roundToDouble() * CanvasMetrics.grid;

/// A box of [size] centered on [center], its corner on the grid.
CanvasRect boxAt(CanvasPoint center, CanvasSize size) => CanvasRect(
  _onGrid(center.x - size.width / 2),
  _onGrid(center.y - size.height / 2),
  size.width,
  size.height,
);

CanvasNode textCardAt(CanvasPoint center, {String text = ''}) =>
    CanvasNode(content: TextContent(text), frame: boxAt(center, CanvasMetrics.textCardSize));

CanvasNode fileCardAt(CanvasPoint center, String path) =>
    CanvasNode(content: FileContent(path), frame: boxAt(center, CanvasMetrics.fileCardSize));

/// The boxes of [count] file cards side by side in rows, the whole centered on [center].
List<CanvasRect> fileCardBoxes(CanvasPoint center, int count) {
  const size = CanvasMetrics.fileCardSize, gap = CanvasMetrics.grid * 2;
  final columns = math.sqrt(count).ceil(), rows = (count / math.max(1, columns)).ceil();
  double middle(double at, int index, int of, double side) => at + (index - (of - 1) / 2) * (side + gap);
  return [
    for (var i = 0; i < count; i++)
      boxAt(
        CanvasPoint(
          middle(center.x, i % columns, columns, size.width),
          middle(center.y, i ~/ columns, rows, size.height),
        ),
        size,
      ),
  ];
}

CanvasNode linkCardAt(CanvasPoint center, String url) =>
    CanvasNode(content: LinkContent(url), frame: boxAt(center, CanvasMetrics.linkCardSize));

/// A group around [ids] (with room around them), or an empty one at [center].
CanvasNode groupFor(CanvasDoc doc, Set<String> ids, CanvasPoint center) {
  final bounds = ids.isEmpty ? null : doc.boundsOf(ids);
  if (bounds == null) {
    return CanvasNode(content: const GroupContent(), frame: boxAt(center, CanvasMetrics.groupSize));
  }
  const pad = CanvasMetrics.groupPadding;
  return CanvasNode(
    content: const GroupContent(),
    frame: CanvasRect.fromLTRB(bounds.left - pad, bounds.top - pad, bounds.right + pad, bounds.bottom + pad),
  );
}

/// What a link typed or pasted becomes: `https://` added when it has no scheme; null when it
/// isn't one.
String? normalizedUrl(String text) {
  final t = text.trim();
  if (t.isEmpty || t.contains(' ')) return null;
  final withScheme = t.contains('://') ? t : 'https://$t';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty || !uri.host.contains('.')) return null;
  return withScheme;
}
