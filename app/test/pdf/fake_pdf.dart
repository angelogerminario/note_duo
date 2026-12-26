// A PDF without PDFium for widget and model tests: pages of given sizes, their strokes kept
// as the file would (a save applies its changes), nothing drawn (the pages show white).
import 'dart:typed_data';

import 'package:note_duo/pdf/pdf_engine.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

final class FakePdfSource implements PdfSource {
  FakePdfSource({
    List<(double, double)> pages = const [(612, 792), (612, 792)],
    Map<int, List<PdfInk>>? ink,
    this.writable = true,
  }) : sizes = Float64List.fromList([
         for (final (w, h) in pages) ...[w, h],
       ]),
       ink = ink ?? {};

  @override
  Float64List sizes;
  @override
  bool writable;

  /// The strokes in the "file", per page.
  final Map<int, List<PdfInk>> ink;
  final saves = <Map<int, PdfPageChange>>[];

  /// Thrown by the next save (once), as when the file changed elsewhere.
  Exception? failSave;
  bool changed = false, closed = false;
  int reopened = 0;

  @override
  Future<PdfPageInk?> pageInk(int page) async {
    if (page >= sizes.length ~/ 2) return null;
    return (box: PdfPageBox(0, 0, sizes[2 * page], sizes[2 * page + 1]), ink: [...?ink[page]]);
  }

  /// The contents, and what find gives: a word → each match's page and boxes.
  List<PdfContentsLine> lines = const [];
  Map<String, List<(int, List<double>)>> words = const {};

  @override
  Future<List<PdfContentsLine>> contents() async => lines;

  @override
  Future<List<PdfFound>> find(int page, String query) async => [
    for (final (p, boxes) in words[query] ?? const <(int, List<double>)>[])
      if (p == page)
        (boxes: Float64List.fromList(boxes), text: 'Under $query there.', from: 6, to: 6 + query.length),
  ];

  @override
  Future<Uint8List?> renderTile(int page, double scale, int x, int y, int width, int height) async => null;

  @override
  Future<void> save(Map<int, PdfPageChange> changes) async {
    if (failSave case final error?) {
      failSave = null;
      throw error;
    }
    saves.add(changes);
    for (final MapEntry(key: page, value: change) in changes.entries) {
      final ids = {...change.remove, for (final a in change.add) a.id};
      ink[page] = [...?ink[page]?.where((s) => !ids.contains(s.id)), ...change.add];
    }
  }

  @override
  Future<bool> changedOnDisk() async => changed;

  @override
  Future<PdfProblem?> reopen() async {
    changed = false;
    reopened++;
    return null;
  }

  @override
  Future<void> close() async => closed = true;
}

final class FakePdfEngine implements PdfEngine {
  FakePdfEngine(this.source, {this.problem, this.password});

  final FakePdfSource source;
  final PdfProblem? problem;

  /// What opens it, when it is locked.
  final String? password;

  @override
  Future<Object> open(VaultPath path, {String? password}) async {
    if (this.password != null && password != this.password) return PdfProblem.password;
    return problem ?? source;
  }
}
