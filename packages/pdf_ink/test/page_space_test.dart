// Where a point shown on a PDF page is in the page's user space, for each rotation, and a page
// fitted inside a sheet (CANVAS.md §4 "A PDF's pages").
import 'package:pdf_ink/pdf_ink.dart';
import 'package:test/test.dart';

void main() {
  test("a shown page's corners in user space, for each quarter turn", () {
    // A 200 × 100 box from (10, 20): shown 200 × 100, or 100 × 200 turned a quarter.
    PdfPageBox box(int turns) => PdfPageBox(10, 20, 210, 120, quarterTurns: turns);
    expect(box(0).shownSize, (200, 100));
    expect(box(1).shownSize, (100, 200));
    expect(box(0).toPdf(0, 0), (10, 120), reason: 'top-left is top-left');
    expect(box(0).toPdf(200, 100), (210, 20));
    // A quarter turn clockwise: the left edge is on top, its bottom end at the top-left.
    expect(box(1).toPdf(0, 0), (10, 20));
    expect(box(1).toPdf(100, 0), (10, 120));
    expect(box(1).toPdf(0, 200), (210, 20));
    expect(box(2).toPdf(0, 0), (210, 20));
    expect(box(2).toPdf(200, 100), (10, 120));
    // Three quarters: the right edge is on top, its top end at the top-left.
    expect(box(3).toPdf(0, 0), (210, 120));
    expect(box(3).toPdf(100, 200), (10, 20));
  });

  test('a page fitted inside a sheet keeps its shape, centred', () {
    final wide = PageFit(sheetWidth: 400, sheetHeight: 400, pageWidth: 200, pageHeight: 100);
    expect((wide.scale, wide.dx, wide.dy), (2, 0, 100));
    expect(wide.toPage(20, 120), (10, 10));
    final same = PageFit(sheetWidth: 612, sheetHeight: 792, pageWidth: 612, pageHeight: 792);
    expect((same.scale, same.dx, same.dy), (1, 0, 0));
    final tall = PageFit(sheetWidth: 600, sheetHeight: 400, pageWidth: 100, pageHeight: 200);
    expect((tall.scale, tall.dx, tall.dy), (2, 200, 0));
    expect(PageFit(sheetWidth: 10, sheetHeight: 10, pageWidth: 0, pageHeight: 5).scale, 1, reason: 'no page');
  });
}
