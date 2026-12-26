import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import 'board_adds.dart';
import 'board_selection.dart';

// What the selection's buttons, the board's menu and the keys do to the board, as pure functions:
// the selection's color, pasting, copied text.

/// The color every selected thing shares (a drawing's is its strokes'); null when they have
/// none or differ.
CanvasColor? selectionColorOf(CanvasDoc doc, CanvasSelection s) {
  final colors = selectionColors(doc, s), only = colors.length == 1 ? colors.single : null;
  return only == null ? null : CanvasColor(only);
}

/// The colors of the selected things as the file spells them, null for one without.
Set<String?> selectionColors(CanvasDoc doc, CanvasSelection s) {
  final colors = <String?>{};
  for (final node in doc.nodes) {
    if (!s.nodes.contains(node.id)) continue;
    if (node.ink case final ink?) {
      colors.addAll(ink.strokes.map((stroke) => stroke.color?.raw));
    } else {
      colors.add(node.color?.raw);
    }
  }
  for (final ref in s.strokes) {
    if (doc.placedStroke(ref) case final stroke?) colors.add(stroke.color?.raw);
  }
  for (final edge in doc.edges) {
    if (s.edges.contains(edge.id)) colors.add(edge.color?.raw);
  }
  return colors;
}

/// What acts on whole nodes (a move, a group, the order, alignment) acts on the selected
/// strokes in a drawing of their own ([each]: one per stroke, each its own element): [doc] with
/// them taken out of their drawings (`taken`: the new drawings), the selection with those
/// drawings in their place.
({CanvasDoc doc, CanvasSelection selection, List<String> taken}) withStrokesTaken(
  CanvasDoc doc,
  CanvasSelection s, {
  bool each = false,
}) {
  if (s.strokes.isEmpty) return (doc: doc, selection: s, taken: const []);
  var next = doc;
  final taken = <String>[];
  // From the last of each drawing: taking a stroke out leaves the places of those before it.
  final Iterable<Iterable<StrokeRef>> groups = each
      ? ([...s.strokes]..sort((a, b) => b.index.compareTo(a.index))).map((r) => [r])
      : [s.strokes];
  for (final refs in groups) {
    if (next.detachStrokes(refs) case final r?) {
      next = r.doc;
      taken.add(r.id);
    }
  }
  return (doc: next, selection: CanvasSelection(nodes: {...s.nodes, ...taken}, edges: s.edges), taken: taken);
}

/// Drawing [taken] (from [withStrokesTaken]) joined to a drawing it is near now (else it stays
/// as it is), and the selection [s] with its strokes in their new places.
({CanvasDoc doc, CanvasSelection selection}) withStrokesJoined(
  CanvasDoc doc,
  CanvasSelection s,
  String taken,
) {
  final joined = doc.joinNearby(taken);
  if (joined == null) return (doc: doc, selection: s);
  final selection = CanvasSelection(
    nodes: s.nodes.difference({taken}),
    edges: s.edges,
    strokes: {...s.strokes, ...joined.strokes},
  ).whole(joined.doc);
  return (doc: joined.doc, selection: selection);
}

/// The arrows' direction when they all share one, else null.
CanvasEdgeDirection? directionOf(CanvasDoc doc, Set<String> edges) {
  final found = {
    for (final e in doc.edges)
      if (edges.contains(e.id)) e.direction,
  };
  return found.length == 1 ? found.single : null;
}

/// [doc] with every arrow in [edges] pointing [direction].
CanvasDoc withDirection(CanvasDoc doc, Set<String> edges, CanvasEdgeDirection direction) =>
    doc.copyWith(edges: [for (final e in doc.edges) edges.contains(e.id) ? e.withDirection(direction) : e]);

/// The selected nodes (and what moves with them: a group's content) moved by a nudge.
CanvasDoc nudged(CanvasDoc doc, Set<String> nodes, double dx, double dy) =>
    doc.move(doc.movingSet(nodes), dx, dy);

/// Copied cards pasted into [doc]: centered on [at], else on the middle of [visible] — or, when
/// the originals are in view, one grid step off them (as a duplicate). Null for an empty one.
({CanvasDoc doc, List<String> ids})? pasteFragment(
  CanvasDoc doc,
  CanvasDoc fragment, {
  CanvasPoint? at,
  required CanvasRect visible,
}) {
  final box = fragment.contentBounds;
  if (box == null) return null;
  final target = at ?? visible.center;
  var dx = target.x - box.centerX, dy = target.y - box.centerY;
  if (at == null && visible.intersects(box)) dx = dy = CanvasMetrics.grid;
  return doc.insert(fragment, dx: dx.roundToDouble(), dy: dy.roundToDouble());
}

/// What copied cards read as in other apps: their texts, web addresses and `[[file]]` links,
/// a blank line apart.
String clipboardTextOf(CanvasDoc fragment) => [
  for (final node in fragment.nodes)
    switch (node.content) {
      TextContent(:final text) => text,
      LinkContent(:final url) => url,
      FileContent(:final path) => '[[$path]]',
      _ => null,
    },
].nonNulls.join('\n\n');

/// Text pasted on the board: a web card when it is a web address, else a text card, centered
/// on [at].
CanvasNode pastedTextCard(String text, CanvasPoint at) {
  final url = normalizedUrl(text);
  return url == null ? textCardAt(at, text: text) : linkCardAt(at, url);
}

/// Whether editing card [node] means something: a text card's text, a note card's note; else a
/// double tap opens it. A web card's page is used once the card is selected (no Use Page).
bool canEditCard(CanvasNode node) => switch (node.content) {
  TextContent() => true,
  FileContent(:final path) => VaultPath(path).kind == VaultItemKind.note,
  _ => false,
};
