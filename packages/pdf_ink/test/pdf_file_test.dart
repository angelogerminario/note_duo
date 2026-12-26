// Writing on a PDF file through the real PDFium (docs/formats/PDF.md): strokes saved as ink
// annotations in an appended update, read back, hidden from the page's drawing; tiles; an
// unfinished update cut off; the worker's requests. PDFs made here, in temporary folders.
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:test/test.dart';

late PDFium pdfium;
late Directory dir;

/// Pages `w` × `h` turned `turns` quarters; a black square at user space (0…40, 0…40) on each.
String _pdfFile(List<({double w, double h, int turns})> pages, {String name = 'a.pdf'}) {
  final doc = pdfium.FPDF_CreateNewDocument();
  for (final (i, p) in pages.indexed) {
    final page = pdfium.FPDFPage_New(doc, i, p.w, p.h);
    pdfium.FPDFPage_SetRotation(page, p.turns);
    final path = pdfium.FPDFPageObj_CreateNewPath(0, 0);
    pdfium
      ..FPDFPath_LineTo(path, 40, 0)
      ..FPDFPath_LineTo(path, 40, 40)
      ..FPDFPath_LineTo(path, 0, 40)
      ..FPDFPath_Close(path)
      ..FPDFPath_SetDrawMode(path, FPDF_FILLMODE_WINDING, 0)
      ..FPDFPageObj_SetFillColor(path, 0, 0, 0, 255)
      ..FPDFPage_InsertObject(page, path)
      ..FPDFPage_GenerateContent(page)
      ..FPDF_ClosePage(page);
  }
  final bytes = savePdf(pdfium, doc)!;
  pdfium.FPDF_CloseDocument(doc);
  final file = File('${dir.path}/$name')..writeAsBytesSync(bytes);
  return file.path;
}

/// A line across the shown page from ([x0], [y]) to ([x1], [y]), pressure 0.5.
PdfInk _line(String id, double x0, double x1, double y, {InkTool tool = InkTool.pen, String? color}) {
  final points = Float64List(3 * 11);
  for (var i = 0; i <= 10; i++) {
    points
      ..[3 * i] = x0 + (x1 - x0) * i / 10
      ..[3 * i + 1] = y
      ..[3 * i + 2] = 0.5;
  }
  return PdfInk(
    id,
    InkStroke(tool: tool, width: 6, color: color == null ? null : CanvasColor(color), points: points),
    argb: 0xFFD03020,
    opacity: tool == InkTool.marker ? 0.38 : 1,
  );
}

PdfFile _open(String path) => PdfFile.open(pdfium, path) as PdfFile;

/// The pixel at ([x], [y]) of a tile drawn at a pixel a point: `0xRRGGBB`.
int _pixel(Uint8List bgra, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return (bgra[i + 2] << 16) | (bgra[i + 1] << 8) | bgra[i];
}

/// Appends [saved] to the file as the app does.
void _append(String path, PdfSaved saved) {
  expect(saved.whole, isFalse);
  File(path).writeAsBytesSync(saved.bytes, mode: FileMode.append, flush: true);
}

void main() {
  setUpAll(() => pdfium = getPdfium()..FPDF_InitLibrary());
  setUp(() => dir = Directory.systemTemp.createTempSync('pdf_file'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('read from memory (Windows): the file can go or change meanwhile, the pages stay', () {
    final path = _pdfFile([(w: 100, h: 200, turns: 0)]);
    final file = PdfFile.open(pdfium, path, inMemory: true) as PdfFile;
    expect(file.info.length, File(path).lengthSync());
    File(path).writeAsStringSync('another file');
    final tile = file.render(0, 1, 0, 0, 100, 200)!;
    expect(_pixel(tile, 100, 10, 190), 0x000000);
    expect(_pixel(tile, 100, 80, 20), 0xFFFFFF);
    file.close();
    expect(PdfFile.open(pdfium, path, inMemory: true), PdfProblem.damaged);
    expect(PdfFile.open(pdfium, '${dir.path}/none.pdf', inMemory: true), PdfProblem.damaged);
  });

  test('strokes saved as an update appended, then read back as drawn', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0), (w: 300, h: 200, turns: 1)]);
    final original = File(path).readAsBytesSync();
    final saved = savePdfFile(pdfium, path, original.length, {
      0: (
        add: [
          _line('nd-a', 20, 120, 50),
          _line('nd-b', 20, 120, 100, tool: InkTool.marker, color: '3'),
        ],
        remove: {},
      ),
      1: (add: [_line('nd-c', 30, 150, 250, tool: InkTool.fountain)], remove: {}),
    });
    expect(saved.bytes.length, lessThan(12000), reason: 'an update, not the PDF again');
    _append(path, saved);

    final file = _open(path);
    addTearDown(file.close);
    expect(file.info.writable, isTrue);
    expect(file.info.sizes, [200, 200, 200, 300]);
    final first = file.pageInk(0)!;
    expect([for (final i in first.ink) i.id], ['nd-a', 'nd-b']);
    final b = first.ink[1].stroke;
    expect((b.tool, b.color?.raw, b.width), (InkTool.marker, '3', 6.0));
    expect(b.points.sublist(0, 3), [20, 100, 0.5]);
    // The color and opacity as drawn come back too (not black, not opaque).
    expect((first.ink[0].argb, first.ink[0].opacity), (0xFFD03020, 1.0));
    expect(first.ink[1].argb, 0xFFD03020);
    expect(first.ink[1].opacity, closeTo(0.38, 0.01));
    // On the turned page the points come back where they were drawn, as shown.
    final c = file.pageInk(1)!.ink.single.stroke;
    expect(c.tool, InkTool.fountain);
    expect(c.points[0], closeTo(30, 0.01));
    expect(c.points[1], closeTo(250, 0.01));
    expect(c.points[c.points.length - 3], closeTo(150, 0.01));
  });

  test('the drawing leaves the app’s strokes out, not another app’s', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0)]);
    _append(
      path,
      savePdfFile(pdfium, path, File(path).lengthSync(), {
        0: (add: [_line('nd-a', 20, 120, 50)], remove: {}),
      }),
    );
    // Another app's ink: its own appearance, its own name.
    using((a) {
      final doc = pdfium.FPDF_LoadDocument(path.toNativeUtf8(allocator: a).cast(), nullptr);
      final page = pdfium.FPDF_LoadPage(doc, 0);
      final annot = pdfium.FPDFPage_CreateAnnot(page, FPDF_ANNOT_INK);
      final rect = a<FS_RECTF>();
      rect.ref
        ..left = 10
        ..bottom = 40
        ..right = 190
        ..top = 60;
      const ap = '0 0 1 rg 10 45 m 190 45 l 190 55 l 10 55 l h f';
      final wide = a<Uint16>(ap.length + 1)..asTypedList(ap.length + 1).setAll(0, [...ap.codeUnits, 0]);
      pdfium
        ..FPDFAnnot_SetRect(annot, rect)
        ..FPDFAnnot_SetAP(annot, FPDF_ANNOT_APPEARANCEMODE_NORMAL, wide.cast())
        ..FPDFPage_CloseAnnot(annot)
        ..FPDF_ClosePage(page);
      final update = _saveIncremental(doc);
      pdfium.FPDF_CloseDocument(doc);
      File(path).writeAsBytesSync(update);
    });
    final file = _open(path);
    addTearDown(file.close);
    expect(file.pageInk(0)!.ink.map((i) => i.id), ['nd-a'], reason: 'only the app’s strokes are read');
    final tile = file.render(0, 1, 0, 0, 200, 200)!;
    expect(_pixel(tile, 200, 70, 50), 0xFFFFFF, reason: 'the app’s stroke (y 50) isn’t drawn');
    expect(_pixel(tile, 200, 100, 150), 0x0000FF, reason: 'the other app’s ink is');
    expect(_pixel(tile, 200, 20, 180), 0x000000, reason: 'the page’s own content too');
  });

  test('a removal and a change by id; the update goes on the last', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0)]);
    _append(
      path,
      savePdfFile(pdfium, path, File(path).lengthSync(), {
        0: (add: [_line('nd-a', 20, 120, 50), _line('nd-b', 20, 120, 100)], remove: {}),
      }),
    );
    final before = File(path).lengthSync();
    final moved = _line('nd-b', 40, 140, 150);
    _append(
      path,
      savePdfFile(pdfium, path, before, {
        0: (add: [moved], remove: {'nd-a', 'nd-b'}),
      }),
    );
    final file = _open(path);
    addTearDown(file.close);
    final ink = file.pageInk(0)!.ink.single;
    expect(ink.id, 'nd-b');
    expect(ink.sameAs(moved), isTrue);
  });

  test('a PDF that changed on disk isn’t written', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0)]);
    expect(
      () => savePdfFile(pdfium, path, File(path).lengthSync() - 1, {
        0: (add: [_line('nd-a', 20, 120, 50)], remove: {}),
      }),
      throwsA(isA<PdfChangedOnDisk>()),
    );
  });

  test('an update cut short is cut off when the PDF opens; other endings stay', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0)]);
    final length = File(path).lengthSync();
    File(path).writeAsStringSync('\r\n7 0 obj\r\n<</Type/Annot/NM(nd-a)/Subt', mode: FileMode.append);
    expect(repairTail(path), isTrue);
    expect(File(path).lengthSync(), length);
    expect(repairTail(path), isFalse);
    File(path).writeAsStringSync('\n\n', mode: FileMode.append);
    expect(repairTail(path), isFalse, reason: 'blank lines after %%EOF aren’t an update');
    expect(File(path).lengthSync(), length + 2);
  });

  test('opening a PDF another program left unfinished changes nothing, and it can be written on', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0)]);
    File(path).writeAsStringSync('\n7 0 obj\n<</Type/Page/Conte', mode: FileMode.append);
    final before = File(path).readAsBytesSync();
    _open(path).close();
    expect(File(path).readAsBytesSync(), before);
    final saved = savePdfFile(pdfium, path, before.length, {
      0: (add: [_line('nd-a', 20, 120, 50)], remove: {}),
    });
    File(path).writeAsBytesSync(saved.bytes, mode: saved.whole ? FileMode.write : FileMode.append);
    final file = _open(path);
    addTearDown(file.close);
    expect(file.pageInk(0)!.ink.single.id, 'nd-a');
  });

  test('a page of kilometers is not drawn whole', () {
    final path = _pdfFile([(w: 1e6, h: 1e6, turns: 0)]);
    final file = _open(path);
    addTearDown(file.close);
    expect(file.render(0, 1, 0, 0, 1000000, 1000000), isNull);
    expect(file.render(0, 1 / 4096, 0, 0, 245, 245), hasLength(245 * 245 * 4));
  });

  test('a stroke that is no number is not the app’s', () {
    const box = PdfPageBox(0, 0, 200, 200);
    String stream(String points, [String w = '3']) =>
        '%NoteDuo-Ink 1 {"t":"pen","w":$w}\n%NoteDuo-Points $points\nNaN 0 0 rg\nf\n';
    for (final bad in ['NaN 1 0.5', '1 Infinity 0.5', '1 1 NaN', '1e300 1 0.5']) {
      expect(strokeFromAppearance(stream(bad), box), isNull, reason: bad);
    }
    expect(strokeFromAppearance(stream('1 1 0.5', '1e999'), box)?.width, 3);
    expect(fillOfAppearance(stream('1 1 0.5')), isNull);
  });

  test('a tile is that part of the page drawn whole', () {
    final path = _pdfFile([(w: 200, h: 200, turns: 0)]);
    final file = _open(path);
    addTearDown(file.close);
    final whole = file.render(0, 2, 0, 0, 400, 400)!;
    final tile = file.render(0, 2, 40, 300, 100, 100)!;
    // The square's edge (user x 40 → 80 px; user y 40 → 400 − 80 = 320 px) at the same place.
    for (final (x, y) in [(10, 10), (39, 30), (41, 30), (50, 19), (50, 21), (99, 99)]) {
      expect(_pixel(tile, 100, x, y), _pixel(whole, 400, 40 + x, 300 + y), reason: '($x, $y)');
    }
    expect(_pixel(tile, 100, 10, 50), 0x000000);
    expect(_pixel(tile, 100, 60, 50), 0xFFFFFF);
  });

  test('the worker opens, reads, draws and saves; a changed file fails as such', () async {
    final path = _pdfFile([(w: 200, h: 200, turns: 0), (w: 100, h: 100, turns: 0)]);
    final worker = await PdfWorker.start();
    addTearDown(worker.stop);
    final pdf = await worker.openFile(path) as OpenPdf;
    expect((pdf.pageCount, pdf.length, pdf.writable), (2, File(path).lengthSync(), true));
    final saved = await worker.save(path, pdf.length, {
      0: (add: [_line('nd-a', 20, 120, 50)], remove: {}),
    });
    _append(path, saved);
    await worker.close(pdf);
    final again = await worker.openFile(path) as OpenPdf;
    expect((await worker.pageInk(again, 0))!.ink.single.id, 'nd-a');
    expect((await worker.renderTile(again, 1, 1, 0, 0, 100, 100))!.length, 100 * 100 * 4);
    await expectLater(worker.save(path, pdf.length, const {}), throwsA(isA<PdfChangedOnDisk>()));
    expect(await worker.openFile('${dir.path}/missing.pdf'), PdfProblem.damaged);
  });

  group('without PDFium', () {
    test('a stroke’s appearance gives the stroke back, on a turned page too', () {
      for (final turns in [0, 1, 2, 3]) {
        final box = PdfPageBox(10, 20, 310, 220, quarterTurns: turns);
        final ink = _line('nd-a', 20, 120, 50, tool: InkTool.brush, color: '#12AB34');
        final content = inkAppearance(ink, box);
        expect(content, startsWith('%NoteDuo-Ink 1 {"t":"brush","c":"#12AB34","w":6.0}\n%NoteDuo-Points '));
        expect(content, contains(' rg\n'));
        expect(content.trimRight(), endsWith('f'));
        final back = strokeFromAppearance(content, box)!;
        expect(back.tool, InkTool.brush);
        expect(back.color!.raw, '#12AB34');
        for (var i = 0; i < back.points.length; i++) {
          expect(back.points[i], closeTo(ink.stroke.points[i], 0.006), reason: 'turns $turns, $i');
        }
      }
      expect(strokeFromAppearance('0 0 1 rg 10 45 m 190 45 l h f', const PdfPageBox(0, 0, 9, 9)), isNull);
      expect(
        strokeFromAppearance('%NoteDuo-Ink 1 {"t":"pen"}\n%NoteDuo-Points 1 2', const PdfPageBox(0, 0, 9, 9)),
        isNull,
      );
    });

    test('an appearance’s fill is read back as its color', () {
      final ink = _line('nd-a', 20, 120, 50);
      const box = PdfPageBox(0, 0, 200, 200);
      expect(fillOfAppearance(inkAppearance(ink, box)), 0xFFD03020);
      expect(fillOfAppearance('%NoteDuo-Ink 1 {}\n%NoteDuo-Points\nf\n'), isNull);
    });

    test('the highlighter’s appearance sets its opacity; the pen’s doesn’t', () {
      const box = PdfPageBox(0, 0, 200, 200);
      expect(inkAppearance(_line('nd-a', 0, 9, 9, tool: InkTool.marker), box), contains('\n/GS gs\n'));
      expect(inkAppearance(_line('nd-a', 0, 9, 9), box), isNot(contains('/GS')));
    });

    test('a page’s change: added, removed, changed (both)', () {
      final a = _line('nd-a', 0, 9, 9), b = _line('nd-b', 0, 9, 19), c = _line('nd-c', 0, 9, 29);
      final b2 = _line('nd-b', 5, 15, 19);
      expect(inkChange([a, b], [a, b]), isNull);
      final change = inkChange([a, b], [b2, c])!;
      expect(change.add.map((i) => i.id), ['nd-b', 'nd-c']);
      expect(change.remove, {'nd-a', 'nd-b'});
    });

    test('unsaved strokes move onto a file changed elsewhere', () {
      final a = _line('nd-a', 0, 9, 9), b = _line('nd-b', 0, 9, 19), c = _line('nd-c', 0, 9, 29);
      final d = _line('nd-d', 0, 9, 39), b2 = _line('nd-b', 5, 15, 19);
      // Saved a, b; here a was erased, b moved, c added; elsewhere d was added.
      final now = rebaseInk([a, b], [b2, c], [a, b, d]);
      expect(now.map((i) => i.id), ['nd-b', 'nd-d', 'nd-c']);
      expect(now.first.sameAs(b2), isTrue);
      // Erased elsewhere and not touched here: gone.
      expect(rebaseInk([a, b], [a, b, c], [b]).map((i) => i.id), ['nd-b', 'nd-c']);
      expect(rebaseInk([a], [a], [d]).map((i) => i.id), ['nd-d']);
    });
  });
}

Uint8List _saveIncremental(FPDF_DOCUMENT doc) {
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
  file.ref
    ..version = 1
    ..WriteBlock = write.nativeFunction;
  pdfium.FPDF_SaveAsCopy(doc, file, FPDF_INCREMENTAL);
  calloc.free(file);
  write.close();
  return out.takeBytes();
}
