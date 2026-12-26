// A PDF's contents, its text looked through, a locked one's password, through the real PDFium
// (docs/formats/PDF.md). The PDFs are made up (macOS' PDFKit): eight pages with chapters.
import 'dart:io';
import 'dart:typed_data';

import 'package:pdf_ink/pdf_ink.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:test/test.dart';

late PDFium pdfium;
final _trees = File('test/fixtures/city_trees.pdf').absolute.path;
final _locked = File('test/fixtures/locked.pdf').absolute.path;

void main() {
  setUpAll(() => pdfium = getPdfium()..FPDF_InitLibrary());

  test('the contents: titles, how deep, the page and how far down it', () {
    final file = PdfFile.open(pdfium, _trees) as PdfFile;
    addTearDown(file.close);
    final lines = file.contents();
    expect(lines.take(4).map((l) => (l.title, l.depth, l.page)), [
      ('Introduction', 0, 0),
      ('Why shade matters', 0, 1),
      ('Heat in a city', 1, 1),
      ('Shade at noon', 1, 1),
    ]);
    expect(lines.last.title, 'Sources');
    expect(lines[0].top, closeTo(50, 1));
    expect(lines[3].top, greaterThan(lines[2].top), reason: 'further down the same page');
  });

  test('a text found on a page, in any case, boxed where it shows', () {
    final file = PdfFile.open(pdfium, _trees) as PdfFile;
    addTearDown(file.close);
    final (w, h) = (file.info.sizes[2], file.info.sizes[3]);
    final found = file.find(1, 'SHADE');
    expect(found, hasLength(4));
    for (final (boxes: box, :text, :from, :to) in found) {
      expect(text.substring(from, to).toLowerCase(), 'shade');
      expect(text, isNot(contains(RegExp(r'[\r\n]|  '))), reason: 'its words on one line');
      expect(box[0], inInclusiveRange(0, w));
      expect(box[2], inInclusiveRange(box[0] + 1, w));
      expect(box[1], inInclusiveRange(0, h));
      expect(box[3], inInclusiveRange(box[1] + 1, h));
    }
    expect(found.first.boxes[1], lessThan(100), reason: 'the title, at the top');
    expect(found.any((f) => f.to < f.text.length && f.from > 0), isTrue, reason: 'words around it');
    expect(file.find(0, 'shade'), isEmpty);
    expect(file.find(99, 'shade'), isEmpty);
    expect(file.find(1, ''), isEmpty);
  });

  test('a locked PDF opens with its password only, to read', () {
    expect(PdfFile.open(pdfium, _locked), PdfProblem.password);
    expect(PdfFile.open(pdfium, _locked, password: 'sun'), PdfProblem.password);
    final file = PdfFile.open(pdfium, _locked, password: 'shade') as PdfFile;
    addTearDown(file.close);
    expect(file.info.sizes.length, 16);
    expect(file.info.writable, isFalse);
    expect(file.find(1, 'shade'), isNotEmpty);
  });

  test('a locked PDF is told from a damaged one by its bytes (Windows)', () {
    expect(PdfFile.saysEncrypted(File(_locked).readAsBytesSync()), isTrue);
    expect(PdfFile.saysEncrypted(Uint8List.fromList('%PDF-1.7 trailer << /Root 1 0 R >>'.codeUnits)), isFalse);
    expect(PdfFile.saysEncrypted(Uint8List(0)), isFalse);
  });

  test('the worker answers the same', () async {
    final worker = await PdfWorker.start();
    addTearDown(worker.stop);
    expect(await worker.openFile(_locked), PdfProblem.password);
    final pdf = await worker.openFile(_locked, password: 'shade') as OpenPdf;
    expect((await worker.contents(pdf)).first.title, 'Introduction');
    expect(await worker.find(pdf, 1, 'shade'), hasLength(4));
    await worker.close(pdf);
  });
}
