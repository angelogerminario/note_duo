// The lasso on a PDF's pages (docs/formats/PDF.md): it selects on the page where it started,
// never across two (a selection moves on one page); a lasso started in the gap between two
// pages takes the nearer one.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/pdf/pdf_document.dart';
import 'package:note_duo/pdf/pdf_gestures.dart';
import 'package:note_duo/pdf/pdf_layout.dart';
import 'package:note_duo/pdf/pdf_tools.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

import 'fake_pdf.dart';

/// A short stroke at ([x], [y]) on its page.
PdfInk _ink(String id, double x, double y) =>
    PdfInk(id, InkStroke(points: Float64List.fromList([x, y, 0.5, x + 40, y, 0.5])));

void main() {
  late PdfDocument document;
  late PdfLayout layout;
  late PdfTools tools;
  late PdfLasso lasso;

  setUp(() async {
    final source = FakePdfSource(
      ink: {
        0: [_ink('nd-low', 100, 760)],
        1: [_ink('nd-high', 100, 30)],
      },
    );
    document = PdfDocument(
      vault: Vault(MemoryFileSystem()),
      path: VaultPath('Paper.pdf'),
      source: source,
      readOnly: false,
    );
    addTearDown(document.dispose);
    document
      ..want(0)
      ..want(1);
    await pumpEventQueue();
    layout = PdfLayout(document.sizes, gap: 10);
    tools = PdfTools();
    addTearDown(tools.dispose);
    lasso = PdfLasso(() => document, () => layout, tools);
  });

  /// A lasso drawn around the rectangle from ([left], [top]) to ([right], [bottom]) (view
  /// points), starting at its corner [from] (0 top left, 1 top right, 2 bottom right,
  /// 3 bottom left).
  void around(double left, double top, double right, double bottom, {int from = 0}) {
    final corners = [Offset(left, top), Offset(right, top), Offset(right, bottom), Offset(left, bottom)];
    lasso.begin();
    for (var i = 0; i <= 4; i++) {
      final c = corners[(from + i) % 4];
      lasso.at(CanvasPoint(c.dx, c.dy), 4);
    }
    lasso.end(commit: true);
  }

  test('a lasso across two pages selects only on the page where it started', () {
    // Page 0 is 0…792, the gap 792…802, page 1 from 802: the strokes are at 760 and 832.
    around(50, 700, 300, 900);
    expect(tools.selected, {
      0: {'nd-low'},
    });
    around(50, 700, 300, 900, from: 2);
    expect(tools.selected, {
      1: {'nd-high'},
    }, reason: 'started at the bottom, on page 1');
  });

  test('started in the gap, it takes the nearer page', () {
    expect(nearestPage(layout, const Offset(100, 794)), 0);
    expect(nearestPage(layout, const Offset(100, 800)), 1);
    expect(nearestPage(layout, const Offset(100, 5000)), 1);
  });

  test('the selection then moves on its page, all of it', () {
    around(50, 700, 300, 900);
    lasso.begin();
    for (final y in <double>[760, 750, 730, 710]) {
      lasso.at(CanvasPoint(120, y), 4);
    }
    lasso.end(commit: true);
    final moved = document.inkOn(0)!.single.stroke.points;
    expect(moved[1], 710, reason: 'up by 50 on its page');
    expect(document.inkOn(1)!.single.stroke.points[1], 30, reason: 'the other page’s stroke stays');
  });
}
