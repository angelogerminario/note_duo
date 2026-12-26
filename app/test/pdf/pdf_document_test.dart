// A PDF open to write on (docs/formats/PDF.md), PDFium faked: strokes read a page at a time,
// changes and gestures as undo steps, a save writing only the difference, and a file changed
// elsewhere read again with the unsaved strokes put onto it.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/pdf/pdf_document.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

import 'fake_pdf.dart';

PdfInk _ink(String id, {double y = 10}) =>
    PdfInk(id, InkStroke(points: Float64List.fromList([10, y, 0.5, 50, y, 0.5])));

void main() {
  late FakePdfSource source;
  late PdfDocument document;

  PdfDocument open({bool readOnly = false}) {
    final d = PdfDocument(
      vault: Vault(MemoryFileSystem()),
      path: VaultPath('Paper.pdf'),
      source: source,
      readOnly: readOnly,
    );
    addTearDown(d.dispose);
    return d;
  }

  Future<List<PdfInk>> read(int page) async {
    document.want(page);
    await pumpEventQueue();
    return document.inkOn(page)!;
  }

  setUp(() {
    source = FakePdfSource(
      ink: {
        0: [_ink('nd-a')],
      },
    );
    document = open();
  });

  test('a page’s strokes are read once, when wanted', () async {
    expect(document.inkOn(0), isNull);
    expect((await read(0)).map((s) => s.id), ['nd-a']);
    expect(await read(1), isEmpty);
    document.want(5);
    expect(document.pageCount, 2);
  });

  test('a stroke and an eraser gesture are undo steps; a save writes only the difference', () async {
    final a = (await read(0)).single, b = _ink('nd-b', y: 40);
    document.change({
      0: [a, b],
    });
    expect(document.canUndo, isTrue);
    document.begin();
    document.update(0, [b]);
    document.update(0, const []);
    document.end(commit: true);
    expect(document.inkOn(0), isEmpty);
    document.undo();
    expect(document.inkOn(0), [a, b]);
    document.undo();
    expect(document.inkOn(0), [a]);
    document.redo();
    expect(document.hasUnsavedChanges, isTrue);
    await document.flush();
    final change = source.saves.single[0]!;
    expect(change.add.map((s) => s.id), ['nd-b']);
    expect(change.remove, isEmpty);
    expect(document.hasUnsavedChanges, isFalse);
    await document.flush();
    expect(source.saves, hasLength(1), reason: 'nothing more to write');
  });

  test('a gesture let go without committing puts the strokes back', () async {
    final before = await read(0);
    document
      ..begin()
      ..update(0, const [])
      ..end(commit: false);
    expect(document.inkOn(0), before);
    expect(document.canUndo, isFalse);
  });

  test('a file changed elsewhere is read again, the unsaved strokes put onto it', () async {
    final a = (await read(0)).single, mine = _ink('nd-mine', y: 70);
    document.change({
      0: [a, mine],
    });
    // Another app wrote a stroke of its own since.
    source
      ..ink[0] = [a, _ink('nd-theirs', y: 90)]
      ..failSave = const PdfChangedOnDisk();
    final generation = document.generation;
    await document.flush();
    expect(source.reopened, 1);
    expect(document.generation, generation + 1);
    expect(document.inkOn(0)!.map((s) => s.id), ['nd-a', 'nd-theirs', 'nd-mine']);
    await document.flush();
    expect(source.saves.single[0]!.add.map((s) => s.id), ['nd-mine']);
  });

  test('a read-only vault, or a PDF that can’t be written, takes no strokes', () async {
    document = open(readOnly: true);
    final before = await read(0);
    document.change({
      0: [...before, _ink('nd-b')],
    });
    expect(document.inkOn(0), before);
    source.writable = false;
    document = open();
    await read(0);
    expect(document.canEdit, isFalse);
  });

  test('new ids are nd- and ten base-36 characters, unique', () {
    final ids = {for (var i = 0; i < 200; i++) newInkId()};
    expect(ids, hasLength(200));
    expect(ids.every((id) => RegExp(r'^nd-[0-9a-z]{10}$').hasMatch(id)), isTrue);
  });

  test('ink that can’t be saved: kept and said, until a flush writes it', () async {
    final a = (await read(0)).single, b = _ink('nd-b', y: 40);
    source.failSave = const VaultIoError('No space left on device');
    document.change({
      0: [a, b],
    });
    await document.flush();
    expect(document.saveError, isA<VaultIoError>());
    var heard = 0;
    document.addListener(() => heard++);
    await document.flush();
    expect(document.saveError, isNull);
    expect(heard, greaterThan(0), reason: 'the page takes its words away');
    expect(source.saves.single[0]!.add.map((s) => s.id), ['nd-b']);
  });

  test('ink that can’t be saved, undone: nothing failed', () async {
    final a = (await read(0)).single;
    source.failSave = const VaultIoError('No space left on device');
    document.change({
      0: [a, _ink('nd-b', y: 40)],
    });
    await document.flush();
    document.undo();
    expect(document.saveError, isNull);
  });
}
