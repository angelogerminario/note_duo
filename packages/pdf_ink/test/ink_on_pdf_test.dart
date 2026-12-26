// Ink drawn over a PDF's pages through the real PDFium (CANVAS.md §4 "Export with the ink"):
// each test makes a PDF, draws over it, renders the page as readers show it (a pixel a point)
// and looks where the ink landed. PDFium comes from pdfium_dart's build hook (the network the
// first time).
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:test/test.dart';

late PDFium pdfium;

/// A PDF of blank pages: each `w` × `h`, turned `turns` quarters, cropped to `crop` (left,
/// bottom, right, top), a black square at user space (0…`mark`, 0…`mark`) when `mark` > 0.
Uint8List _pdf(List<({double w, double h, int turns, List<double>? crop, double mark})> pages) {
  final doc = pdfium.FPDF_CreateNewDocument();
  for (final (i, p) in pages.indexed) {
    final page = pdfium.FPDFPage_New(doc, i, p.w, p.h);
    pdfium.FPDFPage_SetRotation(page, p.turns);
    if (p.crop case [final l, final b, final r, final t]) pdfium.FPDFPage_SetCropBox(page, l, b, r, t);
    if (p.mark > 0) {
      final path = pdfium.FPDFPageObj_CreateNewPath(0, 0);
      pdfium
        ..FPDFPath_LineTo(path, p.mark, 0)
        ..FPDFPath_LineTo(path, p.mark, p.mark)
        ..FPDFPath_LineTo(path, 0, p.mark)
        ..FPDFPath_Close(path)
        ..FPDFPath_SetDrawMode(path, FPDF_FILLMODE_WINDING, 0)
        ..FPDFPageObj_SetFillColor(path, 0, 0, 0, 255)
        ..FPDFPage_InsertObject(page, path);
    }
    pdfium
      ..FPDFPage_GenerateContent(page)
      ..FPDF_ClosePage(page);
  }
  final bytes = savePdf(pdfium, doc)!;
  pdfium.FPDF_CloseDocument(doc);
  return bytes;
}

/// Page [index] of [pdf] as shown, a pixel a point: its size and its pixels' colours (RGB).
({int w, int h, int pages, int Function(int x, int y) rgb}) _render(Uint8List pdf, [int index = 0]) =>
    using((arena) {
      final data = arena<Uint8>(pdf.length)..asTypedList(pdf.length).setAll(0, pdf);
      final doc = pdfium.FPDF_LoadMemDocument64(data.cast(), pdf.length, nullptr);
      final pages = pdfium.FPDF_GetPageCount(doc);
      final page = pdfium.FPDF_LoadPage(doc, index);
      final w = pdfium.FPDF_GetPageWidthF(page).round(), h = pdfium.FPDF_GetPageHeightF(page).round();
      final bitmap = pdfium.FPDFBitmap_Create(w, h, 0);
      pdfium
        ..FPDFBitmap_FillRect(bitmap, 0, 0, w, h, 0xffffffff)
        ..FPDF_RenderPageBitmap(bitmap, page, 0, 0, w, h, 0, 0);
      final stride = pdfium.FPDFBitmap_GetStride(bitmap);
      final pixels = Uint8List.fromList(
        pdfium.FPDFBitmap_GetBuffer(bitmap).cast<Uint8>().asTypedList(stride * h),
      );
      pdfium
        ..FPDFBitmap_Destroy(bitmap)
        ..FPDF_ClosePage(page)
        ..FPDF_CloseDocument(doc);
      int rgb(int x, int y) {
        final i = y * stride + x * 4; // BGRx
        return (pixels[i + 2] << 16) | (pixels[i + 1] << 8) | pixels[i];
      }

      return (w: w, h: h, pages: pages, rgb: rgb);
    });

/// A square from ([x], [y]), [side] points wide, as a shape in [argb].
PageShape _square(double x, double y, double side, [int argb = 0xff000000]) => PageShape([
  Float64List.fromList([x, y, x + side, y, x + side, y + side, x, y + side]),
], argb);

bool _dark(int rgb) => (rgb & 0xff) < 60 && ((rgb >> 8) & 0xff) < 60 && (rgb >> 16) < 60;

void main() {
  setUpAll(() {
    pdfium = getPdfium();
    pdfium.FPDF_InitLibrary();
  });

  test('ink lands where it was drawn on the page as shown, for each rotation', () {
    for (final turns in [0, 1, 2, 3]) {
      final pdf = _pdf([(w: 200, h: 100, turns: turns, crop: null, mark: 0)]);
      final (sw, sh) = turns.isOdd ? (100.0, 200.0) : (200.0, 100.0);
      // Near the top-left corner as shown, and nowhere else.
      final out = drawOnPdf(
        pdfium,
        pdf,
        {
          0: [_square(10, 10, 20)],
        },
        sheetWidth: sw,
        sheetHeight: sh,
      )!;
      final page = _render(out);
      expect((page.w, page.h), (sw.round(), sh.round()), reason: '$turns');
      expect(_dark(page.rgb(20, 20)), isTrue, reason: 'ink at the top-left, $turns quarter turns');
      expect(page.rgb(page.w - 20, page.h - 20), 0xffffff, reason: '$turns');
      expect(page.rgb(page.w - 20, 20), 0xffffff, reason: '$turns');
      expect(page.rgb(20, page.h - 20), 0xffffff, reason: '$turns');
    }
  });

  test('a cropped page: the ink is placed on what shows', () {
    final pdf = _pdf([
      (w: 300, h: 300, turns: 0, crop: [100, 100, 250, 200], mark: 0),
    ]);
    final out = drawOnPdf(
      pdfium,
      pdf,
      {
        0: [_square(10, 10, 20)],
      },
      sheetWidth: 150,
      sheetHeight: 100,
    )!;
    final page = _render(out);
    expect((page.w, page.h), (150, 100));
    expect(_dark(page.rgb(20, 20)), isTrue);
    expect(page.rgb(130, 80), 0xffffff);
  });

  test('a page fitted inside a bigger sheet: the sheet points scale down to it', () {
    final pdf = _pdf([(w: 200, h: 100, turns: 0, crop: null, mark: 0)]);
    // The sheet is 400 × 400: the page shows 400 × 200 in its middle (scale 2, 100 down).
    final out = drawOnPdf(
      pdfium,
      pdf,
      {
        0: [_square(20, 120, 40)],
      },
      sheetWidth: 400,
      sheetHeight: 400,
    )!;
    final page = _render(out);
    expect(_dark(page.rgb(20, 20)), isTrue);
    expect(page.rgb(50, 50), 0xffffff, reason: '(10…30, 10…30) on the page, not more');
  });

  test("the page's own content stays; other pages are left alone; a highlighter shows through", () {
    final pdf = _pdf([
      (w: 200, h: 100, turns: 0, crop: null, mark: 30),
      (w: 200, h: 100, turns: 0, crop: null, mark: 30),
    ]);
    final out = drawOnPdf(
      pdfium,
      pdf,
      {
        0: [_square(100, 10, 40, 0x61ff0000)],
        5: [_square(0, 0, 10)],
      },
      sheetWidth: 200,
      sheetHeight: 100,
    )!;
    final first = _render(out);
    expect(first.pages, 2);
    expect(_dark(first.rgb(10, 90)), isTrue, reason: "the page's square, at the bottom-left");
    final marker = first.rgb(120, 30);
    expect(marker >> 16, greaterThan(230), reason: 'red over white');
    expect((marker >> 8) & 0xff, inInclusiveRange(130, 190), reason: 'at 38 %');
    final second = _render(out, 1);
    expect(_dark(second.rgb(10, 90)), isTrue);
    expect(second.rgb(120, 30), 0xffffff);
  });

  test('a shape of two parts fills both; nothing to fill draws nothing; not a PDF: null', () {
    final pdf = _pdf([(w: 200, h: 100, turns: 0, crop: null, mark: 0)]);
    final two = PageShape([
      Float64List.fromList([10, 10, 30, 10, 30, 30, 10, 30]),
      Float64List.fromList([150, 60, 170, 60, 170, 80, 150, 80]),
      Float64List.fromList([1, 1]),
    ], 0xff000000);
    final page = _render(
      drawOnPdf(
        pdfium,
        pdf,
        {
          0: [two, const PageShape([], 0xff000000)],
        },
        sheetWidth: 200,
        sheetHeight: 100,
      )!,
    );
    expect(_dark(page.rgb(20, 20)) && _dark(page.rgb(160, 70)), isTrue);
    expect(page.rgb(90, 50), 0xffffff);
    expect(
      drawOnPdf(pdfium, Uint8List.fromList('not a pdf'.codeUnits), {}, sheetWidth: 1, sheetHeight: 1),
      isNull,
    );
  });
}
