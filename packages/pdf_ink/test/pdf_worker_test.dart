// PDFium on its own isolate (the app's PDF pages and their export): a PDF opened there tells
// its pages' sizes, a page drawn comes back as pixels, ink comes back written. Real PDFium,
// from pdfium_dart's build hook.
import 'dart:typed_data';

import 'package:pdf_ink/pdf_ink.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:test/test.dart';

/// Two pages: 200 × 100 with a black 40-point square at its bottom-left corner (user space),
/// then 300 × 400 turned a quarter (shown 400 × 300).
Uint8List _pdf(PDFium pdfium) {
  final doc = pdfium.FPDF_CreateNewDocument();
  final first = pdfium.FPDFPage_New(doc, 0, 200, 100);
  final square = pdfium.FPDFPageObj_CreateNewPath(0, 0);
  pdfium
    ..FPDFPath_LineTo(square, 40, 0)
    ..FPDFPath_LineTo(square, 40, 40)
    ..FPDFPath_LineTo(square, 0, 40)
    ..FPDFPath_Close(square)
    ..FPDFPath_SetDrawMode(square, FPDF_FILLMODE_WINDING, 0)
    ..FPDFPageObj_SetFillColor(square, 0, 0, 0, 255)
    ..FPDFPage_InsertObject(first, square)
    ..FPDFPage_GenerateContent(first)
    ..FPDF_ClosePage(first);
  final second = pdfium.FPDFPage_New(doc, 1, 300, 400);
  pdfium
    ..FPDFPage_SetRotation(second, 1)
    ..FPDFPage_GenerateContent(second)
    ..FPDF_ClosePage(second);
  final bytes = savePdf(pdfium, doc)!;
  pdfium.FPDF_CloseDocument(doc);
  return bytes;
}

/// The pixel at ([x], [y]) of a [w]-wide `BGRA` picture, as `0xRRGGBB`.
int _rgb(Uint8List bgra, int w, int x, int y) {
  final i = (y * w + x) * 4;
  return (bgra[i + 2] << 16) | (bgra[i + 1] << 8) | bgra[i];
}

void main() {
  late PDFium pdfium;
  late PdfWorker worker;
  late Uint8List pdf;

  setUpAll(() async {
    pdfium = getPdfium()..FPDF_InitLibrary();
    pdf = _pdf(pdfium);
    worker = await PdfWorker.start();
  });
  tearDownAll(() => worker.stop());

  test('a PDF opened tells its pages’ sizes as shown; a page comes back drawn', () async {
    final open = (await worker.open(pdf))!;
    expect(open.pageCount, 2);
    expect(open.size(0), (200.0, 100.0));
    expect(open.size(1), (400.0, 300.0), reason: 'turned a quarter');
    // Twice as sharp: 400 × 200 pixels; the square is at the bottom-left as shown.
    final pixels = (await worker.render(open, 0, 400, 200))!;
    expect(pixels, hasLength(400 * 200 * 4));
    expect(_rgb(pixels, 400, 20, 180), 0x000000);
    expect(_rgb(pixels, 400, 200, 50), 0xffffff);
    expect(await worker.render(open, 5, 10, 10), isNull, reason: 'no such page');
    await worker.close(open);
    expect(await worker.render(open, 0, 10, 10), isNull, reason: 'closed');
  });

  test('ink written by the worker; what isn’t a PDF opens as nothing', () async {
    final out = await worker.drawInk((
      pdf: pdf,
      shapes: {
        0: [
          PageShape([
            Float64List.fromList([150, 10, 190, 10, 190, 50, 150, 50]),
          ], 0xffff0000),
        ],
      },
      sheetWidth: 200,
      sheetHeight: 100,
    ));
    final open = (await worker.open(out!))!;
    final pixels = (await worker.render(open, 0, 200, 100))!;
    expect(_rgb(pixels, 200, 170, 30), 0xff0000, reason: 'red at the top-right as shown');
    expect(_rgb(pixels, 200, 20, 80), 0x000000, reason: 'the page’s own square kept');
    await worker.close(open);
    expect(await worker.open(Uint8List.fromList('not a PDF'.codeUnits)), isNull);
    expect(
      await worker.drawInk((pdf: Uint8List(3), shapes: const {}, sheetWidth: 1, sheetHeight: 1)),
      isNull,
    );
  });

  test('a stopped worker refuses work', () async {
    final other = await PdfWorker.start();
    other.stop();
    expect(other.open(pdf), throwsStateError);
  });
}
