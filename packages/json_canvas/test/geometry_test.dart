import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

const left = CanvasRect(0, 0, 100, 60);
const right = CanvasRect(300, 0, 100, 60);
const below = CanvasRect(0, 300, 100, 60);

void main() {
  group('geometry', () {
    test('arrows without sides take the facing sides', () {
      final r = EdgeRoute.between(left, null, right, null);
      expect((r.fromSide, r.toSide), (CanvasSide.right, CanvasSide.left));
      expect((r.start, r.end), (const CanvasPoint(100, 30), const CanvasPoint(300, 30)));
      final d = EdgeRoute.between(left, null, below, null);
      expect((d.fromSide, d.toSide), (CanvasSide.bottom, CanvasSide.top));
      final fixed = EdgeRoute.between(left, CanvasSide.top, right, null);
      expect(fixed.fromSide, CanvasSide.top);
      expect(fixed.start, const CanvasPoint(50, 0));
      expect(fixed.control1.y, lessThan(0)); // leaves upwards
    });

    test('route middle and arrowhead', () {
      final r = EdgeRoute.between(left, CanvasSide.right, right, CanvasSide.left);
      expect(r.middle.x, closeTo(200, 0.001));
      expect(r.middle.y, closeTo(30, 0.001));
      expect(r.distanceTo(const CanvasPoint(200, 34)), lessThan(4.01));
      final head = r.arrowHead(atStart: false, length: 12, width: 10);
      expect(head[0], r.end);
      expect(head[1].x, closeTo(288, 0.001));
      expect((head[1].y - 30).abs(), closeTo(5, 0.001));
    });

    test('hit order is ink, cards, arrows, groups', () {
      var doc = CanvasDoc()
          .add(
            CanvasNode(
              id: 'g',
              content: const GroupContent(label: 'G'),
              frame: const CanvasRect(-50, -50, 600, 300),
            ),
          )
          .add(CanvasNode(id: 'a', content: const TextContent('a'), frame: left))
          .add(CanvasNode(id: 'b', content: const TextContent('b'), frame: right));
      final edge = doc.connect('a', CanvasSide.right, 'b', CanvasSide.left)!;
      final ink = edge.doc.addStroke(stroke([(10, 10), (90, 50)]))!;
      doc = ink.doc;
      expect(doc.hit(const CanvasPoint(50, 30), tolerance: 6), StrokeHit(ink.id, 0)); // its stroke
      expect(
        doc.hit(const CanvasPoint(80, 10), tolerance: 6),
        const NodeHit('a'),
      ); // in the drawing's box, off its ink
      expect(doc.hit(const CanvasPoint(200, 32), tolerance: 6), EdgeHit(edge.id));
      expect(doc.hit(const CanvasPoint(200, 150), tolerance: 6), isNull); // inside the group: background
      expect(doc.hit(const CanvasPoint(-48, 100), tolerance: 6), const NodeHit('g')); // its border
      expect(doc.hit(const CanvasPoint(0, -60), tolerance: 6), isNull, reason: 'nothing above it');
      // Its name's strip over its top: 28 on screen at 50 % is 56 canvas points.
      expect(doc.hit(const CanvasPoint(200, -90), tolerance: 6), isNull, reason: 'no strip asked for');
      expect(doc.hit(const CanvasPoint(200, -90), tolerance: 6, header: 56), const NodeHit('g'));
      expect(doc.hit(const CanvasPoint(200, -40), tolerance: 6, header: 56), isNull, reason: 'its inside');
      expect(doc.connectable(const CanvasPoint(200, 150))?.id, 'g');
      expect(doc.connectable(const CanvasPoint(350, 30), excluding: 'a')?.id, 'b');
    });

    test('a title strip: its height on screen, at most a third of the card', () {
      const frame = CanvasRect(0, 0, 200, 300);
      expect(CanvasQueries.stripHeight(frame, 28), 28);
      expect(CanvasQueries.stripHeight(frame, 280), 100, reason: 'zoomed far out: a third');
      CanvasNode named(CanvasContent content) => CanvasNode(id: 'n', content: content, frame: frame);
      expect(
        CanvasQueries.drawnFrame(named(const GroupContent(label: 'Plans')), 28),
        const CanvasRect(0, -28, 200, 328),
        reason: 'over the group, whose frame stays as the file has it',
      );
      expect(CanvasQueries.drawnFrame(named(const GroupContent()), 28), frame);
      expect(CanvasQueries.drawnFrame(named(const FileContent('A.md')), 28), frame, reason: 'inside a card');
      final doc = CanvasDoc()
          .add(CanvasNode(id: 'g', content: const GroupContent(), frame: frame))
          .add(
            CanvasNode(
              id: 'h',
              content: const GroupContent(label: ''),
              frame: frame.translate(400, 0),
            ),
          );
      expect(
        doc.hit(const CanvasPoint(100, 10), tolerance: 6, header: 28),
        isNull,
        reason: 'no name: no strip',
      );
      expect(doc.hit(const CanvasPoint(500, 10), tolerance: 6, header: 28), isNull, reason: 'an empty name');
    });

    test('a selection rectangle picks what it touches', () {
      final added = CanvasDoc()
          .add(CanvasNode(id: 'a', content: const TextContent('a'), frame: left))
          .add(CanvasNode(id: 'b', content: const TextContent('b'), frame: right))
          .addStroke(stroke([(500, 500), (600, 600)], width: 2))!;
      final doc = added.doc;
      Set<String> nodesIn(CanvasRect rect) => doc.pickIn(rect).nodes;
      expect(nodesIn(const CanvasRect(50, 20, 100, 100)), {'a'});
      expect(nodesIn(const CanvasRect(50, 20, 300, 100)), {'a', 'b'});
      expect(nodesIn(const CanvasRect(560, 500, 30, 30)), isEmpty); // box corner, no ink
      expect(nodesIn(const CanvasRect(590, 590, 30, 30)), {added.id});
    });

    test('snapping prefers objects, then the grid', () {
      const other = CanvasRect(200, 0, 100, 60);
      final near = CanvasSnap.move(
        const CanvasRect(203, 107, 80, 40),
        others: [other],
        grid: 20,
        tolerance: 6,
      );
      expect((near.dx, near.dy), (-3, -7));
      expect(near.guides, hasLength(1));
      expect(near.guides[0].isVertical, isTrue);
      expect(near.guides[0].position, 200);
      final free = CanvasSnap.move(const CanvasRect(33, 107, 80, 40), others: [], tolerance: 6);
      expect((free.dx, free.dy), (0, 0));
      expect(free.guides, isEmpty);
      final edge = CanvasSnap.edge(
        297,
        vertical: true,
        spanStart: 0,
        spanEnd: 10,
        others: [other],
        grid: 20,
        tolerance: 6,
      );
      expect(edge.value, 300);
      expect(edge.guide, isNotNull);
    });

    test('fit shows the whole rect', () {
      final fit = CanvasViewport.fit(
        const CanvasRect(0, 0, 1000, 500),
        const CanvasSize(400, 800),
        padding: 50,
        minZoom: 0.1,
        maxZoom: 1,
      );
      expect(fit.zoom, 0.3);
      expect(fit.center, const CanvasPoint(500, 250));
      final small = CanvasViewport.fit(
        const CanvasRect(0, 0, 10, 10),
        const CanvasSize(400, 800),
        padding: 50,
        minZoom: 0.1,
        maxZoom: 1,
      );
      expect(small.zoom, 1);
    });

    test('the outline covers the stroke and simplify keeps its shape', () {
      final s = stroke([(0, 0), (50, 0), (50, 50)], width: 6);
      final outline = InkGeometry.outline(s);
      expect(outline.contains(const CanvasPoint(25, 1)), isTrue);
      expect(outline.contains(const CanvasPoint(51, 25)), isTrue);
      expect(outline.contains(const CanvasPoint(50.5, -0.5)), isTrue); // the corner
      expect(outline.contains(const CanvasPoint(25, 25)), isFalse);
      expect(outline.bounds!.inset(-0.5, -0.5).containsRect(s.bounds!), isTrue);
      final line = Float64List.fromList([
        for (var i = 0; i <= 100; i++) ...[i.toDouble(), i == 50 ? 0.05 : 0, 0.5],
      ]);
      expect(InkGeometry.simplify(line, 0.3).length ~/ 3, 2);
      final bent = Float64List.fromList([
        for (var i = 0; i <= 100; i++) ...[i.toDouble(), i <= 50 ? 0 : i - 50.0, 0.5],
      ]);
      final kept = InkGeometry.simplify(bent, 0.3);
      expect([for (var i = 0; i < kept.length; i += 3) kept[i]], [0, 50, 100]);
    });
  });

  group('geometry', () {
    test('rect containment is half-open and touching boxes do not intersect', () {
      const r = CanvasRect(0, 0, 10, 10);
      expect(r.contains(CanvasPoint.zero), isTrue);
      expect(r.contains(const CanvasPoint(10, 5)), isFalse);
      expect(r.intersects(const CanvasRect(10, 0, 5, 5)), isFalse);
      expect(r.intersects(const CanvasRect(9.5, 0, 5, 5)), isTrue);
      expect(r.intersects(const CanvasRect(5, 5, 0, 0)), isTrue);
      expect(r.containsRect(r), isTrue);
      // An inset larger than the box leaves nothing.
      expect(r.inset(6, 6).contains(const CanvasPoint(5, 5)), isFalse);
      expect(r.inset(6, 6).intersects(r), isFalse);
      expect(const CanvasRect(0.2, -0.7, 1.1, 1).integral, const CanvasRect(0, -1, 2, 2));
    });

    test('a single point has a round outline; a marker a band of its width (its chisel: ink_tools_test)', () {
      final dot = InkGeometry.outline(stroke([(10, 10)], width: 4));
      expect(dot.polygons, hasLength(1));
      expect(dot.contains(const CanvasPoint(11, 11)), isTrue);
      expect(dot.contains(const CanvasPoint(13, 13)), isFalse);
      final marker = InkGeometry.outline(stroke([(0, 0), (40, 0)], width: 8, tool: InkTool.marker));
      expect(marker.contains(const CanvasPoint(20, 3.9)), isTrue);
      expect(marker.contains(const CanvasPoint(20, 4.1)), isFalse);
      expect(InkGeometry.outline(InkStroke(points: Float64List(0))).isEmpty, isTrue);
    });

    test('an arrow being pulled starts at the side and ends at the finger', () {
      final r = EdgeRoute.toPoint(left, CanvasSide.bottom, const CanvasPoint(50, 200));
      expect((r.start, r.end, r.toSide), (const CanvasPoint(50, 60), const CanvasPoint(50, 200), null));
      expect(r.control1.y, greaterThan(60));
    });
  });
}
