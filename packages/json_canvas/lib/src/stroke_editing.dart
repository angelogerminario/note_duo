import 'editing.dart';
import 'geometry.dart';
import 'ink.dart';
import 'model.dart';

// Strokes as elements of their own: a board selects, moves, resizes, colors and deletes single
// strokes, while the file keeps them together in drawings as before (CANVAS.md §4: a drawing
// is a group node with `noteduo.ink`). A stroke is addressed by its drawing and its place
// among the drawing's strokes. Strokes taken out to be moved go into a drawing of their own,
// which joins a drawing it is dropped near.

/// Drawing `node`'s stroke number `index`.
typedef StrokeRef = ({String node, int index});

/// What a selection picks of a board's drawings: drawings whole as `nodes` (with the cards
/// and groups it picks), parts of drawings as `strokes`.
typedef StrokePick = ({Set<String> nodes, Set<StrokeRef> strokes});

extension StrokeEditing on CanvasDoc {
  /// The stroke of [ref] as the board shows it: canvas coordinates, its width scaled with a
  /// resized drawing. Null when it is gone.
  InkStroke? placedStroke(StrokeRef ref) {
    final node = this.node(ref.node);
    final ink = node?.ink;
    if (node == null || ink == null || ref.index < 0 || ref.index >= ink.strokes.length) return null;
    return ink.placement(node.frame).strokeToCanvas(ink.strokes[ref.index]);
  }

  /// The box around the strokes of [refs] as shown, their width included; null for none.
  CanvasRect? strokeBoundsOf(Iterable<StrokeRef> refs) =>
      unionOf(refs.map((r) => placedStroke(r)?.bounds).whereType<CanvasRect>());

  /// Every stroke of drawing [id] (none for another node).
  Set<StrokeRef> strokesOf(String id) => {
    for (var i = 0; i < (node(id)?.ink?.strokes.length ?? 0); i++) (node: id, index: i),
  };

  /// [refs] still on the board, with every drawing they cover whole as that drawing's node.
  StrokePick wholeDrawings(Iterable<StrokeRef> refs) {
    final nodes = <String>{}, strokes = <StrokeRef>{};
    for (final MapEntry(key: id, value: indices) in _byNode(refs).entries) {
      if (indices.length == node(id)!.ink!.strokes.length) {
        nodes.add(id);
      } else {
        strokes.addAll([for (final i in indices) (node: id, index: i)]);
      }
    }
    return (nodes: nodes, strokes: strokes);
  }

  /// What a selection rectangle picks: the cards and groups it touches, the drawings whose
  /// every stroke it touches (a point of it inside), and the strokes it touches of the others.
  StrokePick pickIn(CanvasRect rect) {
    final nodes = <String>{}, strokes = <StrokeRef>{};
    for (final node in this.nodes) {
      if (!node.frame.intersects(rect)) continue;
      final ink = node.ink;
      if (ink == null) {
        nodes.add(node.id);
        continue;
      }
      final placement = ink.placement(node.frame);
      final touched = [
        for (var i = 0; i < ink.strokes.length; i++)
          if (_touches(placement.strokeToCanvas(ink.strokes[i]), rect)) i,
      ];
      if (touched.isEmpty) continue;
      if (touched.length == ink.strokes.length) {
        nodes.add(node.id);
      } else {
        strokes.addAll([for (final i in touched) (node: node.id, index: i)]);
      }
    }
    return (nodes: nodes, strokes: strokes);
  }

  /// Without the strokes of [refs]; drawings left empty go, with their arrows.
  CanvasDoc removeStrokes(Iterable<StrokeRef> refs) {
    final taken = _byNode(refs);
    if (taken.isEmpty) return this;
    final list = <CanvasNode>[];
    final emptied = <String>{};
    for (final node in nodes) {
      final indices = taken[node.id];
      if (indices == null) {
        list.add(node);
      } else if (node.withoutStrokes(indices) case final rest?) {
        list.add(rest);
      } else {
        emptied.add(node.id);
      }
    }
    final doc = copyWith(nodes: list);
    return emptied.isEmpty ? doc : doc.remove(nodes: emptied);
  }

  /// Takes the strokes of [refs] out of their drawings into a new drawing of their own, where
  /// they are shown, just above the topmost drawing they came from (as [removeStrokes] leaves
  /// those). Null when none of [refs] is on the board.
  ({CanvasDoc doc, String id})? detachStrokes(Iterable<StrokeRef> refs) {
    final taken = _byNode(refs);
    final drawing = _drawingOf(_placed(taken));
    if (drawing == null) return null;
    final rest = removeStrokes(refs);
    // Above the last drawing they came from that is still there, else where the first one was.
    final after = rest.nodes.lastIndexWhere((n) => taken.containsKey(n.id));
    final first = nodes.indexWhere((n) => taken.containsKey(n.id));
    final list = [...rest.nodes]..insert(after >= 0 ? after + 1 : first.clamp(0, rest.nodes.length), drawing);
    return (doc: rest.copyWith(nodes: list), id: drawing.id);
  }

  /// A copy of the strokes of [refs], moved by [dx], [dy], as a new drawing on top.
  ({CanvasDoc doc, String id})? copyStrokes(Iterable<StrokeRef> refs, {double dx = 0, double dy = 0}) {
    final drawing = _drawingOf([for (final s in _placed(_byNode(refs))) translateStroke(s, dx, dy)]);
    return drawing == null ? null : (doc: add(drawing), id: drawing.id);
  }

  /// The strokes of [refs] colored [color] (null: the theme's text color).
  CanvasDoc setStrokeColor(Iterable<StrokeRef> refs, CanvasColor? color) {
    final taken = _byNode(refs);
    if (taken.isEmpty) return this;
    return copyWith(
      nodes: [
        for (final node in nodes)
          if (taken[node.id] case final indices?)
            node.copyWith(
              content: InkContent(
                node.ink!.copyWith(
                  strokes: [
                    for (final (i, s) in node.ink!.strokes.indexed)
                      indices.contains(i) ? s.withColor(color) : s,
                  ],
                ),
              ),
            )
          else
            node,
      ],
    );
  }

  /// Drawing [id] where it was dropped: near another drawing (as a stroke drawn there would
  /// join it, see `addStroke`), its strokes join that drawing (the topmost) and it goes.
  /// Returns where its strokes are now; null when it stays a drawing of its own.
  ({CanvasDoc doc, Set<StrokeRef> strokes})? joinNearby(
    String id, {
    double joinDistance = CanvasMetrics.inkJoinDistance,
  }) {
    final node = this.node(id);
    final ink = node?.ink;
    if (node == null || ink == null) return null;
    final index = nodes.lastIndexWhere(
      (n) => n.id != id && n.isInk && n.frame.inset(-joinDistance, -joinDistance).intersects(node.frame),
    );
    if (index < 0) return null;
    final target = nodes[index];
    final placement = ink.placement(node.frame);
    final joined = target.withStrokesAdded([for (final s in ink.strokes) placement.strokeToCanvas(s)]);
    final before = target.ink!.strokes.length, after = joined.ink!.strokes.length;
    final doc = copyWith(nodes: [for (final n in nodes) n.id == target.id ? joined : n]).remove(nodes: {id});
    return (doc: doc, strokes: {for (var i = before; i < after; i++) (node: target.id, index: i)});
  }

  /// [refs] on the board, as drawing id → stroke indices.
  Map<String, Set<int>> _byNode(Iterable<StrokeRef> refs) {
    final out = <String, Set<int>>{};
    for (final r in refs) {
      final count = node(r.node)?.ink?.strokes.length ?? 0;
      if (r.index >= 0 && r.index < count) (out[r.node] ??= {}).add(r.index);
    }
    return out;
  }

  /// The strokes of [taken] in canvas coordinates, in the board's drawing order.
  List<InkStroke> _placed(Map<String, Set<int>> taken) => [
    for (final node in nodes)
      if (taken[node.id] case final indices?)
        for (final (i, s) in node.ink!.strokes.indexed)
          if (indices.contains(i)) node.ink!.placement(node.frame).strokeToCanvas(s),
  ];
}

extension DrawingEditing on CanvasNode {
  /// This drawing without its strokes at [indices], its box shrunk to what is left; null when
  /// none is left. A resized drawing keeps its box (its strokes keep their scale).
  CanvasNode? withoutStrokes(Set<int> indices) => withStrokesReplaced({for (final i in indices) i: const []});

  /// This drawing with its strokes at [replaced]'s indices each replaced by its list (in the
  /// drawing's own coordinates; empty: taken out), its box shrunk to what is left; null when
  /// none is left. A resized drawing keeps its box (its strokes keep their scale).
  CanvasNode? withStrokesReplaced(Map<int, List<InkStroke>> replaced) {
    final ink = this.ink!;
    final left = [
      for (final (i, s) in ink.strokes.indexed) ...replaced[i] ?? [s],
    ];
    if (left.isEmpty) return null;
    var drawing = ink.copyWith(strokes: left);
    var frame = this.frame;
    final strokeBounds = drawing.strokeBounds;
    if (ink.placement(frame).isIdentityScale && strokeBounds != null) {
      // Stroke coordinates differ from canvas coordinates by a fixed shift; the box shrinks to
      // what is left with the same shift, so the strokes are written back unchanged.
      final shiftX = frame.left - ink.reference.left, shiftY = frame.top - ink.reference.top;
      frame = strokeBounds.translate(shiftX, shiftY).integral;
      drawing = drawing.copyWith(reference: frame.translate(-shiftX, -shiftY));
    }
    return copyWith(frame: frame, content: InkContent(drawing));
  }

  /// This drawing with [strokes] (canvas coordinates) added on top, its box grown around them.
  CanvasNode withStrokesAdded(Iterable<InkStroke> strokes) {
    var ink = this.ink!;
    final placement = ink.placement(frame);
    if (!placement.isIdentityScale) {
      // The drawing was resized: settle its strokes at their shown size before adding to it.
      ink = ink.copyWith(
        reference: frame,
        strokes: [for (final s in ink.strokes) placement.strokeToCanvas(s).quantized],
      );
    }
    // The fixed shift between stroke and canvas coordinates stays as the box grows, so the
    // strokes already there are written back unchanged.
    final shiftX = frame.left - ink.reference.left, shiftY = frame.top - ink.reference.top;
    final added = [for (final s in strokes) translateStroke(s, -shiftX, -shiftY).quantized];
    final box = unionOf([frame, ...strokes.map((s) => s.bounds).whereType<CanvasRect>()])!.integral;
    return copyWith(
      frame: box,
      content: InkContent(
        ink.copyWith(reference: box.translate(-shiftX, -shiftY), strokes: [...ink.strokes, ...added]),
      ),
    );
  }
}

/// A new drawing of [strokes] (canvas coordinates); null when they have no points.
CanvasNode? _drawingOf(List<InkStroke> strokes) {
  final box = unionOf(strokes.map((s) => s.bounds).whereType<CanvasRect>())?.integral;
  if (box == null) return null;
  return CanvasNode(
    content: InkContent(InkDrawing(reference: box, strokes: [for (final s in strokes) s.quantized])),
    frame: box,
  );
}

bool _touches(InkStroke stroke, CanvasRect rect) {
  for (var i = 0; i < stroke.length; i++) {
    if (rect.contains(stroke.point(i))) return true;
  }
  return false;
}
