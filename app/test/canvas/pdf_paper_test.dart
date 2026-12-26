// A PDF's pages (CANVAS.md §4 "A PDF's pages"): how sharp a page is drawn at a zoom.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/paper_pdf.dart';

void main() {
  test('a page is drawn as sharp as the zoom needs, in doublings, never under a quarter', () {
    expect(pdfPixelsPerPoint(1, 3), 4);
    expect(pdfPixelsPerPoint(1, 2), 2);
    expect(pdfPixelsPerPoint(1.2, 2), 4);
    expect(pdfPixelsPerPoint(0.3, 1), 0.5);
    expect(pdfPixelsPerPoint(0.01, 2), 0.25);
  });
}
