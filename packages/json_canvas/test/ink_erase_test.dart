// The Eraser that takes away only the ink it touches (CANVAS.md §3 "Eraser"): a stroke cut
// where the ring crosses it, into the parts left; a drawing left empty goes.
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('cutAround', () {
    final line = Float64List.fromList([0, 0, 0.2, 100, 0, 0.8]);

    test('a ring across the middle leaves two parts, cut at its edge, pressure interpolated', () {
      final parts = cutAround(line, 50, 3, 5)!;
      expect(parts, hasLength(2));
      final [left, right] = parts;
      expect(left.sublist(0, 3), [0, 0, 0.2]);
      expect(left[3], closeTo(46, 1e-9), reason: '√(5² − 3²) = 4 before the middle');
      expect(left[5], closeTo(0.2 + 0.6 * 0.46, 1e-9));
      expect(right[0], closeTo(54, 1e-9));
      expect(right.sublist(3), [100, 0, 0.8]);
    });

    test('far away: untouched (null); over all of it: nothing left', () {
      expect(cutAround(line, 50, 20, 5), isNull);
      expect(cutAround(line, 50, 0, 80), isEmpty);
      expect(cutAround(Float64List.fromList([5, 5, 0.5]), 6, 5, 2), isEmpty, reason: 'a dot');
      expect(cutAround(Float64List.fromList([5, 5, 0.5]), 20, 5, 2), isNull);
    });

    test('at an end: one part left; across a corner of a bent line: both arms kept', () {
      final end = cutAround(line, 100, 0, 10)!.single;
      expect(end[3], closeTo(90, 1e-9));
      final bent = Float64List.fromList([0, 0, 0.5, 50, 0, 0.5, 50, 50, 0.5]);
      final [a, b] = cutAround(bent, 50, 0, 5)!;
      expect(a[3], closeTo(45, 1e-9));
      expect(b[0], 50);
      expect(b[1], closeTo(5, 1e-9));
      expect(b.sublist(3), [50, 50, 0.5]);
    });
  });

  group('eraseInk', () {
    test('a stroke the ring crosses becomes two strokes in its drawing; the other stays', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (100, 0)]))!;
      final id = added.id;
      var doc = added.doc.addStroke(stroke([(0, 20), (100, 20)]))!.doc;
      expect(doc.eraseInk(const CanvasPoint(50, 60), 8), isNull);
      doc = doc.eraseInk(const CanvasPoint(50, 0), 8)!;
      final ink = doc.node(id)!.ink!;
      expect(ink.strokes, hasLength(3), reason: 'two parts, then the untouched stroke');
      final placement = ink.placement(doc.node(id)!.frame);
      final [left, right, other] = [for (final s in ink.strokes) placement.strokeToCanvas(s)];
      // The ring of 8 and the stroke's half width of 2: cut 10 either side of 50.
      expect(left.point(left.length - 1).x, closeTo(40, 0.01));
      expect(right.point(0).x, closeTo(60, 0.01));
      expect((left.width, left.tool), (4, InkTool.pen));
      expect(other.point(0), const CanvasPoint(0, 20));
    });

    test('a resized drawing keeps its scale: the parts come back where they were shown', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (100, 0)]))!;
      var doc = added.doc;
      final node = doc.node(added.id)!;
      // Twice as wide on the board.
      doc = doc.copyWith(
        nodes: [
          node.copyWith(
            frame: CanvasRect(node.frame.left, node.frame.top, node.frame.width * 2, node.frame.height),
          ),
        ],
      );
      final shown = doc.node(added.id)!;
      final before = shown.ink!.placement(shown.frame).strokeToCanvas(shown.ink!.strokes.single);
      final middle = before.point(0).x + (before.point(1).x - before.point(0).x) / 2;
      doc = doc.eraseInk(CanvasPoint(middle, 0), 6)!;
      final after = doc.node(added.id)!;
      final parts = [for (final s in after.ink!.strokes) after.ink!.placement(after.frame).strokeToCanvas(s)];
      expect(parts, hasLength(2));
      expect(parts.first.point(0).x, closeTo(before.point(0).x, 0.05));
      expect(parts.last.point(1).x, closeTo(before.point(1).x, 0.05));
    });

    test('erasing all of a drawing takes it away, with its arrows', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (10, 0)]))!;
      var doc = added.doc.copyWith(
        edges: [CanvasEdge(fromNode: added.id, toNode: added.id)],
      );
      doc = doc.eraseInk(const CanvasPoint(5, 0), 20)!;
      expect(doc.nodes, isEmpty);
      expect(doc.edges, isEmpty);
    });
  });
}
