import 'dart:math' as math;
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

// The pen types, the highlighter's chisel, shapes and straight lines (CANVAS.md §2, §4).

Float64List _line(double x0, double y0, double x1, double y1, {int n = 20, double pressure = 0.5}) =>
    Float64List.fromList([
      for (var i = 0; i <= n; i++) ...[x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, pressure],
    ]);

/// How far the outline reaches across the unit direction (dx, dy): max − min of the projections.
double _across(InkOutline outline, double dx, double dy) {
  var low = double.infinity, high = -double.infinity;
  for (final p in outline.polygons) {
    for (var i = 0; i < p.length; i += 2) {
      final v = p[i] * dx + p[i + 1] * dy;
      low = math.min(low, v);
      high = math.max(high, v);
    }
  }
  return high - low;
}

void main() {
  group('the file', () {
    test('every tool keeps its name; an unknown one draws as the pen', () {
      for (final tool in InkTool.values) {
        final added = CanvasDoc().addStroke(
          InkStroke(tool: tool, width: 4, points: _line(0, 0, 50, 50, n: 3)),
        )!;
        final text = added.doc.encode();
        expect(text, contains('"t":"${tool.name}"'));
        expect(CanvasDoc.decode(text).node(added.id)!.ink!.strokes.single.tool, tool);
      }
      expect(InkTool.named('crayon'), InkTool.pen);
      expect(InkTool.named(null), InkTool.pen);
    });
  });

  group('the highlighter', () {
    test('a chisel standing upright: a band as tall as its width, square ends', () {
      final across = InkGeometry.outlineOf(InkTool.marker, 20, _line(0, 0, 100, 0));
      final box = across.bounds!;
      expect(box.top, closeTo(-10, 1e-6));
      expect(box.bottom, closeTo(10, 1e-6));
      expect(box.left, closeTo(-2.5, 1e-6), reason: 'a quarter of the width thick');
      expect(box.right, closeTo(102.5, 1e-6));
      // A square end: its corners are inked (a round cap would leave them bare).
      expect(across.contains(const CanvasPoint(101.5, 9.5)), isTrue);
      expect(across.contains(const CanvasPoint(-1.5, -9.5)), isTrue);
    });

    test('going down the page it is narrow', () {
      final down = InkGeometry.outlineOf(InkTool.marker, 20, _line(0, 0, 0, 100));
      expect(down.bounds!.width, closeTo(5, 1e-6));
      expect(down.bounds!.height, closeTo(120, 1e-6));
    });

    test('a tap leaves the nib itself', () {
      final dot = InkGeometry.outlineOf(InkTool.marker, 16, Float64List.fromList([10, 10, 0.5]));
      expect(dot.polygons, hasLength(1));
      expect(dot.bounds!.height, closeTo(16, 1e-6));
      expect(dot.bounds!.width, closeTo(4, 1e-6));
    });
  });

  test('the fountain pen: broad going down to the right, a hairline going up to the right', () {
    const r = math.sqrt1_2;
    final down = InkGeometry.outlineOf(InkTool.fountain, 16, _line(0, 0, 60, 60));
    final up = InkGeometry.outlineOf(InkTool.fountain, 16, _line(0, 60, 60, 0));
    // Across the stroke's own direction.
    expect(_across(down, r, -r), closeTo(16, 0.5));
    expect(_across(up, r, r), closeTo(2, 0.5));
    // Pressure lengthens the nib.
    final hard = InkGeometry.outlineOf(InkTool.fountain, 16, _line(0, 0, 60, 60, pressure: 1));
    expect(_across(hard, r, -r), greaterThan(_across(down, r, -r) + 3));
  });

  test('the fineliner keeps its width whatever the pressure', () {
    for (final p in [0.05, 0.5, 1.0]) {
      expect(InkGeometry.radius(InkTool.fineliner, 6, p), 3);
    }
    expect(InkGeometry.radius(InkTool.pen, 6, 1), greaterThan(InkGeometry.radius(InkTool.pen, 6, 0.1)));
  });

  test('the brush follows the pressure strongly, its ends tapered', () {
    expect(InkGeometry.radius(InkTool.brush, 10, 1), closeTo(7.5, 1e-9));
    expect(InkGeometry.radius(InkTool.brush, 10, 0.05), lessThan(1));
    final stroke = InkGeometry.outlineOf(InkTool.brush, 10, _line(0, 0, 200, 0, n: 80));
    final middle = InkGeometry.radius(InkTool.brush, 10, 0.5);
    expect(stroke.contains(CanvasPoint(100, middle * 0.9)), isTrue);
    expect(stroke.contains(CanvasPoint(2, middle * 0.9)), isFalse, reason: 'thin at the start');
    expect(stroke.contains(CanvasPoint(198, middle * 0.9)), isFalse, reason: 'thin at the end');
  });

  test('the pencil follows the pressure a little', () {
    final soft = InkGeometry.radius(InkTool.pencil, 4, 0), hard = InkGeometry.radius(InkTool.pencil, 4, 1);
    expect(soft, closeTo(1.4, 1e-9));
    expect(hard, closeTo(2.6, 1e-9));
  });

  group('shapes', () {
    const a = CanvasPoint(10, 20), b = CanvasPoint(110, 80);

    List<(double, double)> xy(Float64List p) => [for (var i = 0; i < p.length; i += 3) (p[i], p[i + 1])];

    test('every point at the even pressure', () {
      for (final shape in InkShape.values) {
        final p = shapePoints(shape, a, b);
        for (var i = 2; i < p.length; i += 3) {
          expect(p[i], shapePressure);
        }
      }
    });

    test('a line from one point to the other', () {
      expect(xy(shapePoints(InkShape.line, a, b)), [(10.0, 20.0), (110.0, 80.0)]);
    });

    test('a rectangle in the box, closed, whichever way it was dragged', () {
      final box = [(10.0, 20.0), (110.0, 20.0), (110.0, 80.0), (10.0, 80.0), (10.0, 20.0)];
      expect(xy(shapePoints(InkShape.rectangle, a, b)), box);
      expect(xy(shapePoints(InkShape.rectangle, b, a)), box);
    });

    test('an ellipse inside the box, closed', () {
      final p = xy(shapePoints(InkShape.ellipse, a, b));
      expect(p.first.$1, closeTo(p.last.$1, 1e-9));
      expect(p.first.$2, closeTo(p.last.$2, 1e-9));
      expect(p.length, greaterThan(24));
      for (final (x, y) in p) {
        final nx = (x - 60) / 50, ny = (y - 50) / 30;
        expect(nx * nx + ny * ny, closeTo(1, 1e-9));
      }
    });

    test('a triangle with its point at the top middle', () {
      expect(xy(shapePoints(InkShape.triangle, a, b)), [
        (60.0, 20.0),
        (110.0, 80.0),
        (10.0, 80.0),
        (60.0, 20.0),
      ]);
    });

    test('an arrow: tail to point, then both barbs from the point', () {
      final p = xy(shapePoints(InkShape.arrow, a, b, width: 2));
      expect(p, hasLength(5));
      expect(p[0], (10.0, 20.0));
      expect(p[1], (110.0, 80.0));
      expect(p[3], (110.0, 80.0));
      // The barbs sit behind the point, one each side of the shaft, the same length.
      double side((double, double) q) => (100 * (q.$2 - 20) - 60 * (q.$1 - 10)).sign;
      expect(side(p[2]), -side(p[4]));
      double dist((double, double) q) => math.sqrt(math.pow(q.$1 - 110, 2) + math.pow(q.$2 - 80, 2));
      expect(dist(p[2]), closeTo(dist(p[4]), 1e-9));
      expect(dist(p[2]), closeTo(16, 1e-9), reason: '10 + 3 × the width');
    });

    test('a short arrow keeps a head in proportion', () {
      final p = xy(shapePoints(InkShape.arrow, const CanvasPoint(0, 0), const CanvasPoint(10, 0), width: 3));
      expect(math.sqrt(math.pow(p[2].$1 - 10, 2) + math.pow(p[2].$2, 2)), closeTo(4, 1e-9));
    });
  });

  test('a held stroke straightened: from its start to its end, at its mean pressure', () {
    final wobbly = Float64List.fromList([0, 0, 0.2, 10, 3, 0.4, 20, -2, 0.6, 30, 1, 0.8]);
    expect(straightened(wobbly), [0, 0, 0.5, 30, 1, 0.5]);
    expect(straightened(wobbly, end: const CanvasPoint(40, 5)), [0, 0, 0.5, 40, 5, 0.5]);
    expect(straightened(Float64List(0)), isEmpty);
  });
}
