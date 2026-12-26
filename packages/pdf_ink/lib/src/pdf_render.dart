import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

/// The PDF in [bytes] opened from a copy in native memory (PDFium reads it while the document
/// is open): the document and the copy, which [closePdf] frees. Null when PDFium can't open
/// it (damaged, a password).
(FPDF_DOCUMENT, Pointer<Uint8>)? openPdf(PDFium pdfium, Uint8List bytes) {
  final data = malloc<Uint8>(bytes.isEmpty ? 1 : bytes.length);
  data.asTypedList(bytes.length).setAll(0, bytes);
  final doc = pdfium.FPDF_LoadMemDocument64(data.cast(), bytes.length, nullptr);
  if (doc == nullptr) {
    malloc.free(data);
    return null;
  }
  return (doc, data);
}

void closePdf(PDFium pdfium, (FPDF_DOCUMENT, Pointer<Uint8>) pdf) {
  pdfium.FPDF_CloseDocument(pdf.$1);
  malloc.free(pdf.$2);
}

/// [doc]'s pages' sizes as shown (points: the crop box, its rotation applied), as `width,
/// height` pairs.
Float64List pageSizes(PDFium pdfium, FPDF_DOCUMENT doc) {
  final count = pdfium.FPDF_GetPageCount(doc);
  final out = Float64List(count * 2);
  using((arena) {
    final size = arena<FS_SIZEF>();
    for (var i = 0; i < count; i++) {
      if (pdfium.FPDF_GetPageSizeByIndexF(doc, i, size) == 0) continue;
      out[2 * i] = _side(size.ref.width);
      out[2 * i + 1] = _side(size.ref.height);
    }
  });
  return out;
}

double _side(double points) => points.isFinite ? points.clamp(0, 1e7) : 0;

/// Whether a drawing of [width] × [height] pixels is one the app makes: 256 MB at most, whatever a file says.
bool drawable(int width, int height) => width > 0 && height > 0 && width <= (64 << 20) ~/ height;

/// Page [index] of [doc] drawn [width] × [height] pixels on white, its annotations (filled
/// forms) included: `BGRA` bytes, row after row. Null when the page can't be loaded.
Uint8List? renderPage(PDFium pdfium, FPDF_DOCUMENT doc, int index, int width, int height) {
  if (!drawable(width, height)) return null;
  final page = pdfium.FPDF_LoadPage(doc, index);
  if (page == nullptr) return null;
  final stride = width * 4;
  final pixels = malloc<Uint8>(stride * height);
  try {
    final bitmap = pdfium.FPDFBitmap_CreateEx(width, height, FPDFBitmap_BGRA, pixels.cast(), stride);
    if (bitmap == nullptr) return null;
    try {
      pdfium.FPDFBitmap_FillRect(bitmap, 0, 0, width, height, 0xffffffff);
      pdfium.FPDF_RenderPageBitmap(bitmap, page, 0, 0, width, height, 0, FPDF_ANNOT);
      return Uint8List.fromList(pixels.asTypedList(stride * height));
    } finally {
      pdfium.FPDFBitmap_Destroy(bitmap);
    }
  } finally {
    malloc.free(pixels);
    pdfium.FPDF_ClosePage(page);
  }
}
