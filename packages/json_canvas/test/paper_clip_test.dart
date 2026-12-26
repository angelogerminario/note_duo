// Ink on a paper canvas is cut at the pages' edges (CANVAS.md §4 "Paper"): a stroke on a page
// stays as it is, one off the pages goes, one crossing an edge is cut there (the point and its
// pressure interpolated), one crossing a gap becomes two, and one coming back is a new part.
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

Float64List _points(List<double> xyp) => Float64List.fromList(xyp);

void main() {
  // Two A4 pages at (0, 0): the first 0–842, a gap to 866, the second 866–1708.
  final paper = CanvasPaper(count: 2);

  test('on a page, in a gap, beside the stack', () {
    expect(paper.onPage(10, 10), isTrue);
    expect(paper.onPage(10, 850), isFalse, reason: 'the gap');
    expect(paper.onPage(10, 900), isTrue);
    expect(paper.onPage(-5, 10), isFalse);
    expect(paper.onPage(600, 10), isFalse);
    expect(paper.onPage(10, 1800), isFalse);
  });

  test('a stroke on one page comes back as it is; one off the pages goes', () {
    final on = _points([10, 10, 0.5, 100, 100, 0.5, 200, 50, 0.5]);
    expect(identical(paper.clip(on).single, on), isTrue);
    expect(paper.clip(_points([-50, 10, 0.5, -10, 100, 0.5])), isEmpty);
    expect(paper.clip(_points([-50, 10, 0.5])), isEmpty, reason: 'a dot off the page');
    expect(paper.clip(_points([50, 10, 0.5])), hasLength(1), reason: 'a dot on it');
    expect(paper.clip(Float64List(0)), isEmpty);
  });

  test('off the right edge: cut there, the point and pressure interpolated', () {
    final parts = paper.clip(_points([495, 100, 0.2, 695, 100, 0.6]));
    expect(parts.single, [495, 100, 0.2, 595, 100, closeTo(0.4, 1e-9)]);
  });

  test('from beside the page onto it: the part on it, from its edge', () {
    final parts = paper.clip(_points([-100, 100, 0.5, 100, 100, 0.5, 200, 120, 0.5]));
    expect(parts.single, [0, 100, 0.5, 100, 100, 0.5, 200, 120, 0.5]);
  });

  test('off and back on: two parts', () {
    final parts = paper.clip(_points([500, 10, 0.5, 700, 10, 0.5, 700, 50, 0.5, 500, 50, 0.5]));
    expect(parts, hasLength(2));
    expect(parts[0], [500, 10, 0.5, 595, 10, 0.5]);
    expect(parts[1], [595, 50, 0.5, 500, 50, 0.5]);
  });

  test('down across the gap, and up: a part on each page, in the stroke’s order', () {
    final down = paper.clip(_points([100, 800, 0.5, 100, 900, 0.5]));
    expect(down, hasLength(2));
    expect(down[0], [100, 800, 0.5, 100, 842, 0.5]);
    expect(down[1], [100, 866, 0.5, 100, 900, 0.5]);
    final up = paper.clip(_points([100, 900, 0.5, 100, 800, 0.5]));
    expect(up[0], [100, 900, 0.5, 100, 866, 0.5]);
    expect(up[1], [100, 842, 0.5, 100, 800, 0.5]);
  });

  test('touching a corner only: nothing', () {
    expect(paper.clip(_points([-10, -10, 0.5, 0, 0, 0.5, -10, 10, 0.5])), isEmpty);
  });
}
