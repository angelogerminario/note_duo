import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:pdf_ink/pdf_ink.dart';

import '../ink/ink_paint.dart';
import '../ink/live_ink.dart';
import '../surface/board_viewport.dart';
import 'pdf_document.dart';
import 'pdf_find.dart';
import 'pdf_gestures.dart';
import 'pdf_layout.dart';
import 'pdf_tiles.dart';
import 'pdf_tools.dart';

final _paths = Expando<Path>('stroke outline');

/// [ink]'s outline as a path, made once.
Path strokePath(PdfInk ink) => _paths[ink] ??= inkPath(InkGeometry.outline(ink.stroke));

/// Each page's strokes recorded once as a picture, again when they change.
class PdfInkPictures {
  final _pictures = <int, (List<PdfInk>, ui.Picture)>{};

  ui.Picture? of(int page, List<PdfInk> ink) {
    final kept = _pictures[page];
    if (kept != null && identical(kept.$1, ink)) return kept.$2;
    kept?.$2.dispose();
    _pictures.remove(page);
    if (ink.isEmpty) return null;
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
    for (final s in ink) {
      canvas.drawPath(strokePath(s), inkPaint(s.stroke.tool, Color(s.argb)));
    }
    final picture = recorder.endRecording();
    _pictures[page] = (ink, picture);
    return picture;
  }

  /// Lets the pictures of pages outside [pages] go.
  void keepOnly(Set<int> pages) {
    _pictures.removeWhere((page, kept) {
      if (pages.contains(page)) return false;
      kept.$2.dispose();
      return true;
    });
  }

  void dispose() => keepOnly(const {});
}

/// The colours around and on the pages; `match` and `shown`: behind the find bar's matches and the
/// one it is at.
typedef PdfLook = ({Color gap, BoxShadow shadow, Color match, Color shown, Color accent, double roundness});

/// A PDF's pages in view on the desk: each a white sheet with a soft shadow, PDFium's drawing of it (the small one scaled
/// while the zoom's comes, [PdfTiles]), the app's strokes over it (cut at its edges), the
/// selection outlined, and the lasso being drawn.
class PdfPainter extends CustomPainter {
  PdfPainter({
    required this.document,
    required this.layout,
    required this.viewport,
    required this.tiles,
    required this.pictures,
    required this.tools,
    required this.found,
    required this.pop,
    required this.look,
    required this.pixelRatio,
  }) : super(repaint: Listenable.merge([document, viewport, tiles, tools, found, pop]));

  final PdfDocument document;
  final PdfLayout layout;
  final BoardViewport viewport;
  final PdfTiles tiles;
  final PdfInkPictures pictures;
  final PdfTools tools;
  final PdfFind found;

  /// How far the match shown has grown (`FoundPop.value`).
  final Animation<double> pop;
  final PdfLook look;
  final double pixelRatio;

  static final _white = Paint()..color = const Color(0xFFFFFFFF);
  static final _image = Paint()
    ..filterQuality = FilterQuality.low
    ..isAntiAlias = false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = look.gap);
    final seen = viewport.visibleWorld(size), scale = viewport.scale;
    canvas
      ..save()
      ..translate(viewport.offset.dx, viewport.offset.dy)
      ..scale(scale);
    // The same on the screen at every zoom; all under the pages, none on the page before.
    final shadow = Paint()
      ..color = look.shadow.color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, look.shadow.blurSigma / scale);
    for (final page in layout.pagesIn(seen)) {
      canvas.drawRect(layout.pages[page].shift(look.shadow.offset / scale), shadow);
    }
    final level = PdfTiles.levelFor(scale * pixelRatio);
    for (final page in layout.pagesIn(seen)) {
      final rect = layout.pages[page];
      canvas
        ..drawRect(rect, _white)
        ..save()
        ..clipRect(rect);
      _drawPage(canvas, page, rect, seen, level);
      _drawFound(canvas, page, rect, scale);
      if (document.inkOn(page) case final ink?) {
        if (pictures.of(page, ink) case final picture?) {
          canvas
            ..save()
            ..translate(rect.left, rect.top)
            ..drawPicture(picture)
            ..restore();
        }
        _drawSelected(canvas, page, rect, ink, scale);
      }
      canvas.restore();
    }
    _drawLasso(canvas, scale);
    canvas.restore();
  }

  void _drawPage(Canvas canvas, int page, Rect rect, Rect seen, double level) {
    final w = rect.width, h = rect.height, low = PdfTiles.smallLevel(w, h);
    void draw(TileKey key) {
      final image = tiles.image(key);
      if (image == null) return;
      final (x, y, pw, ph) = PdfTiles.pixels(key, w, h);
      final l = key.level;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, pw.toDouble(), ph.toDouble()),
        Rect.fromLTWH(rect.left + x / l, rect.top + y / l, pw / l, ph / l),
        _image,
      );
    }

    draw((page: page, level: low, column: -1, row: -1));
    if (level <= low) return;
    final area = seen.intersect(rect).shift(-rect.topLeft);
    // The level below and above first (a zoom going on), then the zoom's own.
    for (final l in [level / 2, if (level < PdfTiles.maxLevel) level * 2, level]) {
      if (l <= low) continue;
      PdfTiles.covering(page, l, w, h, area).forEach(draw);
    }
  }

  /// The matches on [page], marked as with a highlighter: the text stays black over it. The one shown
  /// is drawn last, stronger and with a line round it.
  void _drawFound(Canvas canvas, int page, Rect rect, double scale) {
    void mark(int i, double around, Iterable<Paint> paints) {
      final b = found.matches[i].boxes, corner = Radius.circular(2 * look.roundness);
      for (var k = 0; k + 3 < b.length; k += 4) {
        final box = Rect.fromLTRB(b[k], b[k + 1], b[k + 2], b[k + 3]).shift(rect.topLeft).inflate(around);
        for (final paint in paints) {
          canvas.drawRRect(RRect.fromRectAndRadius(box, corner), paint);
        }
      }
    }

    Paint highlighter(Color color, double strength) => Paint()
      ..blendMode = BlendMode.multiply
      ..color = Color.alphaBlend(color.withValues(alpha: strength), const Color(0xFFFFFFFF));
    final other = highlighter(look.match, 0.4);
    int? shown;
    for (final i in found.on(page)) {
      i == found.current ? shown = i : mark(i, 1, [other]);
    }
    if (shown == null) return;
    // The line and the jump are as large on the screen at every zoom.
    mark(shown, 1 + (1 + 8 * pop.value) / scale, [
      highlighter(look.shown, 0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 / scale
        ..color = look.shown,
    ]);
  }

  void _drawSelected(Canvas canvas, int page, Rect rect, List<PdfInk> ink, double scale) {
    final ids = tools.selected[page];
    if (ids == null || ids.isEmpty) return;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 / scale
      ..color = look.accent;
    canvas
      ..save()
      ..translate(rect.left, rect.top);
    for (final s in ink) {
      if (ids.contains(s.id)) canvas.drawPath(strokePath(s), outline);
    }
    canvas.restore();
    if (selectionBounds(document, layout, tools) case final bounds?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds.inflate(6 / scale), Radius.circular(6 * look.roundness / scale)),
        outline..color = look.accent.withValues(alpha: 0.6),
      );
    }
  }

  void _drawLasso(Canvas canvas, double scale) {
    final lasso = tools.lasso;
    if (lasso == null || lasso.length < 2) return;
    final path = Path()..addPolygon(lasso, false);
    canvas
      ..drawPath(path, Paint()..color = look.accent.withValues(alpha: 0.08))
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / scale
          ..color = look.accent,
      );
  }

  @override
  bool shouldRepaint(PdfPainter old) =>
      old.layout != layout || old.look != look || old.pixelRatio != pixelRatio || old.document != document;
}
