import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart';

// PDFs read and written on (docs/formats/PDF.md) and drawn on paper canvases (CANVAS.md §4
// "A PDF's pages"): PDFium on an isolate of its own (`PdfWorker`), bundled by
// `pdfium_flutter` on every target (internal 657).

/// The app's PDFium worker, started the first time a PDF is drawn or written; stopped with
/// the app.
final pdfWorkerProvider = FutureProvider<PdfWorker>((ref) async {
  final worker = await PdfWorker.start();
  ref.onDispose(worker.stop);
  return worker;
});
