// The lasso (CANVAS.md §3 "Lasso"): what is mostly inside the path it draws; on paper, a
// selection takes only what is on the page where it started.
import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

/// A closed lasso around the rectangle from ([l], [t]) to ([r], [b]), starting at its top left
/// or ([fromBottom]) its bottom right.
List<CanvasPoint> around(double l, double t, double r, double b, {bool fromBottom = false}) {
  final corners = [CanvasPoint(l, t), CanvasPoint(r, t), CanvasPoint(r, b), CanvasPoint(l, b)];
  return fromBottom ? [...corners.sublist(2), ...corners.sublist(0, 2)] : corners;
}

/// The first point's height of every stroke [pick] holds (a drawing's every stroke).
Set<double> heights(CanvasDoc doc, StrokePick pick) => {
  for (final r in {...pick.strokes, for (final id in pick.nodes) ...doc.strokesOf(id)})
    doc.placedStroke(r)!.point(0).y,
};

void main() {
  test('polygonContains: even–odd, the lasso closed from its last point to its first', () {
    final square = around(0, 0, 10, 10);
    expect(polygonContains(square, 5, 5), isTrue);
    expect(polygonContains(square, 15, 5), isFalse);
    expect(polygonContains(square, 5, -1), isFalse);
  });

  group('pickInside', () {
    test('a card mostly inside, not one a lasso only crosses; a drawing whole as its node', () {
      var doc = CanvasDoc(nodes: [card('in', 10, 10, 80, 40), card('half', 60, 100, 100, 40)]);
      final added = doc.addStroke(stroke([(20, 300), (80, 300)]))!;
      doc = added.doc;
      final pick = doc.pickInside(around(0, 0, 100, 400));
      expect(pick.nodes, {'in', added.id});
      expect(pick.strokes, isEmpty);
    });

    test('strokes mostly inside of a drawing whose others are out: those strokes', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (100, 0)]))!;
      final doc = added.doc.addStroke(stroke([(0, 10), (100, 10)]))!.doc;
      expect(doc.node(added.id)!.ink!.strokes, hasLength(2), reason: 'one drawing');
      final pick = doc.pickInside(around(-10, -5, 110, 5));
      expect(pick.nodes, isEmpty);
      expect(heights(doc, pick), {0});
      expect(doc.pickInside(around(-10, -5, 30, 5)).strokes, isEmpty, reason: 'a fifth of it inside');
    });

    test('too few points: nothing', () {
      expect(
        CanvasDoc(nodes: [card('a', 0, 0)]).pickInside(const [CanvasPoint(0, 0), CanvasPoint(9, 9)]).nodes,
        isEmpty,
      );
    });
  });

  group('on paper', () {
    // A4: page 0 from 0 to 842, the gap to 866, page 1 from there.
    CanvasDoc twoPages() {
      var doc = CanvasDoc(paper: CanvasPaper(id: 'p', count: 2));
      doc = doc.addStroke(stroke([(100, 820), (200, 820)]))!.doc;
      doc = doc.addStroke(stroke([(100, 880), (200, 880)]))!.doc;
      return doc.copyWith(
        nodes: [...doc.nodes, card('low', 300, 800, 100, 30), card('high', 300, 875, 100, 30)],
      );
    }

    test('nearestPage: in the gap, the nearer page', () {
      final paper = CanvasPaper(count: 3);
      expect(paper.nearestPage(100), 0);
      expect(paper.nearestPage(850), 0);
      expect(paper.nearestPage(860), 1);
      expect(paper.nearestPage(99999), 2);
    });

    test('a lasso across two pages takes only what is on the page where it started', () {
      final doc = twoPages();
      final lasso = around(50, 780, 450, 920);
      final top = doc.onPageOf(doc.pickInside(lasso), lasso.first);
      expect(heights(doc, top), {820});
      expect(top.nodes.where((id) => doc.node(id)!.ink == null), {'low'});
      final bottomLasso = around(50, 780, 450, 920, fromBottom: true);
      final bottom = doc.onPageOf(doc.pickInside(bottomLasso), bottomLasso.first);
      expect(heights(doc, bottom), {880});
      expect(bottom.nodes.where((id) => doc.node(id)!.ink == null), {'high'});
    });

    test('the selection rectangle too; an endless canvas keeps all', () {
      final doc = twoPages();
      final rect = CanvasRect.fromLTRB(50, 780, 450, 920);
      expect(heights(doc, doc.onPageOf(doc.pickIn(rect), const CanvasPoint(450, 920))), {880});
      final endless = CanvasDoc(nodes: doc.nodes);
      expect(heights(endless, endless.onPageOf(endless.pickIn(rect), const CanvasPoint(450, 920))), {
        820,
        880,
      });
    });
  });
}
