// Strokes as elements of their own on a board, kept in drawings in the file.
import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

/// A drawing of three strokes, apart from each other, at (0, 0)…(200, 10), and a card on top.
({CanvasDoc doc, String id}) _three() {
  var doc = CanvasDoc();
  String? id;
  for (final x in [0.0, 100.0, 190.0]) {
    final r = doc.addStroke(stroke([(x, 0), (x + 10, 10)]), joinDistance: 200)!;
    doc = r.doc;
    id = r.id;
  }
  return (doc: doc.add(card('c', 500, 500)), id: id!);
}

/// Checks a pick field by field (a record compares sets and lists by identity).
void _expectPick(StrokePick pick, Set<String> nodes, Set<StrokeRef> strokes) {
  expect(pick.nodes, nodes);
  expect(pick.strokes, strokes);
}

List<(double, double)> _points(InkStroke s) => [for (var i = 0; i < s.length; i++) (s.x(i), s.y(i))];

void main() {
  group('strokes on a board', () {
    test('a tap hits the nearest stroke of the top drawing', () {
      final (:doc, :id) = _three();
      expect(doc.node(id)!.ink!.strokes, hasLength(3), reason: 'one drawing in the file');
      expect(doc.hit(const CanvasPoint(105, 5), tolerance: 6), StrokeHit(id, 1));
      expect(doc.hit(const CanvasPoint(196, 4), tolerance: 6), StrokeHit(id, 2));
      expect(
        doc.hit(const CanvasPoint(50, 5), tolerance: 6),
        isNull,
        reason: 'between strokes: the background',
      );
      expect(StrokeHit(id, 1) == NodeHit(id) || NodeHit(id) == StrokeHit(id, 1), isFalse);
    });

    test('a selection rectangle picks strokes; all of a drawing, the drawing', () {
      final (:doc, :id) = _three();
      _expectPick(doc.pickIn(const CanvasRect(90, -5, 40, 20)), {}, {(node: id, index: 1)});
      expect(doc.pickIn(const CanvasRect(-5, -5, 120, 20)).strokes, {
        (node: id, index: 0),
        (node: id, index: 1),
      });
      _expectPick(doc.pickIn(const CanvasRect(-5, -5, 600, 600)), {id, 'c'}, {});
    });

    test('strokes that make a whole drawing are the drawing; strokes gone are dropped', () {
      final (:doc, :id) = _three();
      _expectPick(doc.wholeDrawings(doc.strokesOf(id)), {id}, {});
      final some = doc.wholeDrawings([(node: id, index: 2), (node: id, index: 7), (node: 'c', index: 0)]);
      _expectPick(some, {}, {(node: id, index: 2)});
    });

    test('a stroke taken out goes into a drawing of its own, where it was', () {
      final (:doc, :id) = _three();
      final before = doc.node(id)!.ink!.strokes;
      final r = doc.detachStrokes([(node: id, index: 2)])!;
      final rest = r.doc.node(id)!, own = r.doc.node(r.id)!;
      expect(rest.ink!.strokes, [before[0], before[1]], reason: 'the others are written back unchanged');
      expect(rest.frame, const CanvasRect(-2, -2, 114, 14), reason: 'its box shrinks to what is left');
      expect(_points(r.doc.placedStroke((node: r.id, index: 0))!), [(190.0, 0.0), (200.0, 10.0)]);
      expect(own.frame, const CanvasRect(188, -2, 14, 14));
      expect([for (final n in r.doc.nodes) n.id], [id, r.id, 'c'], reason: 'just above its drawing');
      final read = CanvasDoc.decode(r.doc.encode());
      expect(read.node(r.id)!.ink!.strokes, hasLength(1));
      expect(read.node(id)!.ink!.strokes, hasLength(2));
    });

    test('strokes taken out of a resized drawing keep their shown size', () {
      final (:doc, :id) = _three();
      final frame = doc.node(id)!.frame;
      final big = doc.resize(id, CanvasRect(frame.left, frame.top, frame.width * 2, frame.height * 2));
      final shown = big.placedStroke((node: id, index: 1))!;
      final r = big.detachStrokes([(node: id, index: 1)])!;
      final own = r.doc.placedStroke((node: r.id, index: 0))!;
      expect(own.width, shown.width);
      expect(_points(own), _points(shown.quantized));
      expect(r.doc.node(id)!.frame, big.node(id)!.frame, reason: 'a resized drawing keeps its box');
    });

    test('removing every stroke of a drawing removes it, with its arrows', () {
      final (:doc, :id) = _three();
      final linked = doc.connect(id, CanvasSide.right, 'c', CanvasSide.left)!.doc;
      final one = linked.removeStrokes([(node: id, index: 0)]);
      expect(one.node(id)!.ink!.strokes, hasLength(2));
      expect(one.edges, hasLength(1));
      final none = linked.removeStrokes(linked.strokesOf(id));
      expect(none.node(id), isNull);
      expect(none.edges, isEmpty);
      expect(linked.removeStrokes([(node: 'c', index: 0)]), same(linked));
    });

    test('a color, and a copy, for some strokes only', () {
      final (:doc, :id) = _three();
      final red = doc.setStrokeColor([(node: id, index: 1)], const CanvasColor('1'));
      expect([for (final s in red.node(id)!.ink!.strokes) s.color], [null, const CanvasColor('1'), null]);
      final copy = doc.copyStrokes([(node: id, index: 0), (node: id, index: 2)], dx: 0, dy: 40)!;
      expect(copy.doc.nodes.last.id, copy.id, reason: 'on top');
      expect(
        [for (final s in copy.doc.node(copy.id)!.ink!.strokes) _points(s).first],
        [(0.0, 40.0), (190.0, 40.0)],
      );
      expect(copy.doc.node(id), doc.node(id), reason: 'the originals stay');
    });

    test('a drawing dropped near another joins it; far away, it stays its own', () {
      final (:doc, :id) = _three();
      final taken = doc.detachStrokes([(node: id, index: 2)])!;
      final back = taken.doc.move({taken.id}, -60, 20).joinNearby(taken.id)!;
      expect(back.doc.node(taken.id), isNull);
      expect(back.strokes, {(node: id, index: 2)});
      expect(_points(back.doc.placedStroke((node: id, index: 2))!), [(130.0, 20.0), (140.0, 30.0)]);
      expect(back.doc.node(id)!.frame, const CanvasRect(-2, -2, 144, 34));
      expect(taken.doc.move({taken.id}, 0, 400).joinNearby(taken.id), isNull);
      expect(taken.doc.joinNearby('c'), isNull, reason: 'not a drawing');
    });

    test('strokes joining a resized drawing settle it at its shown size', () {
      final (:doc, :id) = _three();
      final frame = doc.node(id)!.frame;
      final big = doc.resize(id, CanvasRect(frame.left, frame.top, frame.width * 2, frame.height * 2));
      final shown = big.placedStroke((node: id, index: 2))!;
      final lone = big.addStroke(stroke([(600, 0), (610, 10)]), joinDistance: 0)!;
      final joined = lone.doc.move({lone.id}, -200, 0).joinNearby(lone.id)!;
      final ink = joined.doc.node(id)!.ink!;
      expect(ink.placement(joined.doc.node(id)!.frame).isIdentityScale, isTrue);
      expect(_points(joined.doc.placedStroke((node: id, index: 2))!), _points(shown.quantized));
      expect(joined.strokes, {(node: id, index: 3)});
    });
  });
}
