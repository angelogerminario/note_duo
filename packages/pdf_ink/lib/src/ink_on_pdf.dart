import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'page_space.dart';

/// A shape to fill over a page: closed polygons (`x, y` pairs, filled with the non-zero rule)
/// in a sheet's points from its top-left corner, and its colour as `0xAARRGGBB`.
final class PageShape {
  const PageShape(this.polygons, this.argb);

  final List<Float64List> polygons;
  final int argb;
}

/// A copy of [pdf] with [shapes] (page index → its shapes) added to its pages' content as filled
/// vector paths, over what is there; everything else is kept. The shapes are in the points of
/// a [sheetWidth] × [sheetHeight] sheet, each PDF page fitted inside it as shown (its crop box,
/// its rotation; [PageFit]). Pages without shapes, or past the last, are left alone. Null when
/// PDFium can't open or save it (a password, damage).
///
/// PDFium must be initialised (`FPDF_InitLibrary`), and nothing else may call it meanwhile: the
/// app runs this on pdfrx's PDFium worker. It takes a while for a long document; never on the
/// UI isolate.
Uint8List? drawOnPdf(
  PDFium pdfium,
  Uint8List pdf,
  Map<int, List<PageShape>> shapes, {
  required double sheetWidth,
  required double sheetHeight,
}) => using((arena) {
  final data = arena<Uint8>(pdf.length)..asTypedList(pdf.length).setAll(0, pdf);
  final doc = pdfium.FPDF_LoadMemDocument64(data.cast(), pdf.length, nullptr);
  if (doc == nullptr) return null;
  try {
    final count = pdfium.FPDF_GetPageCount(doc);
    for (final MapEntry(key: index, value: list) in shapes.entries) {
      if (index < 0 || index >= count || list.isEmpty) continue;
      final page = pdfium.FPDF_LoadPage(doc, index);
      if (page == nullptr) continue;
      try {
        final box = pageBox(pdfium, page, arena);
        final (w, h) = box.shownSize;
        final fit = PageFit(sheetWidth: sheetWidth, sheetHeight: sheetHeight, pageWidth: w, pageHeight: h);
        var added = false;
        for (final shape in list) {
          added = _fill(pdfium, page, shape, box, fit) || added;
        }
        if (added) pdfium.FPDFPage_GenerateContent(page);
      } finally {
        pdfium.FPDF_ClosePage(page);
      }
    }
    return savePdf(pdfium, doc);
  } finally {
    pdfium.FPDF_CloseDocument(doc);
  }
});

/// [page]'s box as shown: its bounding box (the crop box within the media box) and rotation.
PdfPageBox pageBox(PDFium pdfium, FPDF_PAGE page, Arena arena) {
  final rect = arena<FS_RECTF>();
  final turns = pdfium.FPDFPage_GetRotation(page) & 3;
  if (pdfium.FPDF_GetPageBoundingBox(page, rect) == 0) {
    final w = pdfium.FPDF_GetPageWidthF(page), h = pdfium.FPDF_GetPageHeightF(page);
    return turns.isOdd
        ? PdfPageBox(0, 0, h, w, quarterTurns: turns)
        : PdfPageBox(0, 0, w, h, quarterTurns: turns);
  }
  final r = rect.ref;
  return PdfPageBox(r.left, r.bottom, r.right, r.top, quarterTurns: turns);
}

/// [shape] as one path object on [page]; false when it has nothing to fill.
bool _fill(PDFium pdfium, FPDF_PAGE page, PageShape shape, PdfPageBox box, PageFit fit) {
  FPDF_PAGEOBJECT path = nullptr;
  for (final p in shape.polygons) {
    if (p.length < 6) continue;
    for (var i = 0; i + 1 < p.length; i += 2) {
      final (u, v) = fit.toPage(p[i], p[i + 1]);
      final (x, y) = box.toPdf(u, v);
      if (i == 0 && path == nullptr) {
        path = pdfium.FPDFPageObj_CreateNewPath(x, y);
        if (path == nullptr) return false;
      } else if (i == 0) {
        pdfium.FPDFPath_MoveTo(path, x, y);
      } else {
        pdfium.FPDFPath_LineTo(path, x, y);
      }
    }
    pdfium.FPDFPath_Close(path);
  }
  if (path == nullptr) return false;
  final c = shape.argb;
  pdfium
    ..FPDFPath_SetDrawMode(path, FPDF_FILLMODE_WINDING, 0)
    ..FPDFPageObj_SetFillColor(path, (c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff, (c >> 24) & 0xff)
    ..FPDFPage_InsertObject(page, path);
  return true;
}

/// [doc] saved whole (not as an update of the file it was read from); null when PDFium fails.
Uint8List? savePdf(PDFium pdfium, FPDF_DOCUMENT doc) {
  final out = BytesBuilder();
  final write =
      NativeCallable<Int Function(Pointer<FPDF_FILEWRITE_>, Pointer<Void>, UnsignedLong)>.isolateLocal((
        Pointer<FPDF_FILEWRITE_> _,
        Pointer<Void> data,
        int size,
      ) {
        out.add(data.cast<Uint8>().asTypedList(size));
        return 1;
      }, exceptionalReturn: 0);
  final file = calloc<FPDF_FILEWRITE>();
  try {
    file.ref
      ..version = 1
      ..WriteBlock = write.nativeFunction;
    return pdfium.FPDF_SaveAsCopy(doc, file, FPDF_NO_INCREMENTAL) == 0 ? null : out.takeBytes();
  } finally {
    calloc.free(file);
    write.close();
  }
}

/// What [drawOnPdf] needs, sendable to another isolate.
typedef InkPdfJob = ({
  Uint8List pdf,
  Map<int, List<PageShape>> shapes,
  double sheetWidth,
  double sheetHeight,
});

/// [drawOnPdf] with this process's PDFium, already initialised: the task the app hands pdfrx's
/// PDFium worker.
Uint8List? drawOnPdfJob(InkPdfJob job) =>
    drawOnPdf(getPdfium(), job.pdf, job.shapes, sheetWidth: job.sheetWidth, sheetHeight: job.sheetHeight);
