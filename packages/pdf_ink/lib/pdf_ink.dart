/// PDFs drawn and written on with PDFium: the app's strokes as the PDF's ink annotations
/// (docs/formats/PDF.md), pages drawn in tiles, saves appended as updates; and ink over a
/// paper canvas's PDF pages (CANVAS.md §4 "A PDF's pages"). Pure Dart: PDFium through
/// `pdfium_dart`'s FFI bindings.
library;

export 'src/ink_changes.dart';
export 'src/ink_on_pdf.dart';
export 'src/page_space.dart';
export 'src/pdf_annots.dart' show PdfInk, fillOfAppearance, inkAppearance, strokeFromAppearance;
export 'src/pdf_file.dart';
export 'src/pdf_read.dart' show PdfContentsLine, PdfFound;
export 'src/pdf_render.dart';
export 'src/pdf_worker.dart';
