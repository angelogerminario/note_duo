// A PDF's pages as the view lays them out (docs/formats/PDF.md): one under the other, centred
// on the widest; strokes cut at the pages' edges into each page's points; which drawings the
// view asks PDFium for, and at what sharpness.
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/pdf/pdf_layout.dart';
import 'package:note_duo/pdf/pdf_tiles.dart';

void main() {
  final layout = PdfLayout(Float64List.fromList([612, 792, 400, 300, 612, 792]), gap: 10);

  test('pages one under the other, centred on the widest, a gap apart', () {
    expect(layout.pages[1], const Rect.fromLTWH(106, 802, 400, 300));
    expect(layout.height, 792 + 10 + 300 + 10 + 792);
    expect(layout.pageAt(-50), 0);
    expect(layout.pageAt(795), 0, reason: 'a gap is the page above’s');
    expect(layout.pageAt(900), 1);
    expect(layout.pageAt(5000), 2);
    expect(layout.pagesIn(const Rect.fromLTWH(0, 700, 50, 500)).toList(), [0, 2]);
  });

  test('a stroke is cut at the pages’ edges, each part in its page’s points', () {
    // From page 0 down across the gap onto page 1 (beside it on the left: off the page).
    final points = Float64List.fromList([200, 780, 0.5, 200, 820, 0.5, 50, 850, 0.5]);
    final parts = layout.cut(points);
    expect(parts.map((p) => p.$1), [0, 1]);
    final (_, top) = parts[0];
    expect(top.sublist(0, 2), [200, 780]);
    expect(top[4], closeTo(792, 1e-9), reason: 'cut at the bottom edge');
    final (_, below) = parts[1];
    expect(below[0], closeTo(94, 1e-9)); // 200 − 106
    expect(below[1], closeTo(0, 1e-9), reason: 'from the top edge');
    expect(below.length, 9, reason: 'the edge, the turn, then up to the left edge');
    expect(below[6], closeTo(0, 1e-9));
    expect(layout.cut(Float64List.fromList([700, 10, 0.5, 710, 10, 0.5])), isEmpty);
  });

  test('a level is the power of 2 at or above the pixels a point; a page’s small one fits 640', () {
    expect(PdfTiles.levelFor(1.8), 2);
    expect(PdfTiles.levelFor(2), 2);
    expect(PdfTiles.levelFor(0.3), 0.5);
    expect(PdfTiles.levelFor(500), PdfTiles.maxLevel);
    expect(PdfTiles.smallLevel(612, 792), 0.5);
    for (final (w, h) in [(1e7, 1e7), (1e7, 1.0), (0.0, 0.0), (3e5, 2e5)]) {
      final level = PdfTiles.smallLevel(w, h);
      final (_, _, pw, ph) = PdfTiles.pixels((page: 0, level: level, column: -1, row: -1), w, h);
      expect(pw <= PdfTiles.small && ph <= PdfTiles.small, isTrue, reason: '$w × $h points: $pw × $ph');
    }
  });

  test('a page is drawn whole while small, else in tiles; the middle of the view first', () {
    expect(PdfTiles.covering(0, 1, 612, 792, const Rect.fromLTWH(0, 0, 612, 792)).single.column, -1);
    final tiles = PdfTiles.covering(0, 4, 612, 792, const Rect.fromLTWH(0, 0, 200, 100)).toList();
    expect(tiles.map((t) => (t.column, t.row)), [(0, 0), (1, 0)]);
    expect(PdfTiles.pixels((page: 0, level: 4, column: 4, row: 0), 612, 792), (2048, 0, 400, 512));
    final wanted = PdfTiles.wanted(layout, const Rect.fromLTWH(0, 0, 612, 400), 4);
    expect(wanted.first, (page: 0, level: 0.5, column: -1, row: -1), reason: 'the small drawing first');
    expect(wanted[1].level, 4);
    expect(wanted.last.page, 2, reason: 'the pages below, last');
  });
}
