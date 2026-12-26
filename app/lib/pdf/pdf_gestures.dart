import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:json_canvas/json_canvas.dart';
import 'package:pdf_ink/pdf_ink.dart';

import '../ink/ink_input.dart';
import '../ink/ink_tool.dart';
import 'pdf_document.dart';
import 'pdf_layout.dart';
import 'pdf_tools.dart';

// The eraser and the lasso on a PDF's pages (docs/formats/PDF.md): the ink input traces
// them ([InkErase]) in view points; strokes are in their page's points.

final _bounds = Expando<Rect>('stroke bounds');

/// [ink]'s bounds on its page, its width included.
Rect strokeBounds(PdfInk ink) => _bounds[ink] ??= () {
  final s = ink.stroke, p = s.points, half = s.width / 2 + 1;
  if (p.isEmpty) return Rect.zero;
  var minX = p[0], minY = p[1], maxX = p[0], maxY = p[1];
  for (var i = 3; i + 1 < p.length; i += 3) {
    minX = math.min(minX, p[i]);
    maxX = math.max(maxX, p[i]);
    minY = math.min(minY, p[i + 1]);
    maxY = math.max(maxY, p[i + 1]);
  }
  return Rect.fromLTRB(minX - half, minY - half, maxX + half, maxY + half);
}();

/// [drawn] (in the view's own points) as a stroke on each page it is on, one undo step; false when it is
/// on none.
bool addStroke(PdfDocument document, PdfLayout layout, InkStroke drawn, int argb) {
  final pages = <int, List<PdfInk>>{};
  for (final (page, part) in layout.cut(drawn.points)) {
    final now = pages[page] ?? document.inkOn(page);
    if (now == null) continue;
    final stroke = InkStroke(tool: drawn.tool, color: drawn.color, width: drawn.width, points: part);
    pages[page] = [...now, PdfInk(newInkId(), stroke, argb: argb, opacity: inkOpacity(drawn.tool))];
  }
  document.change(pages);
  return pages.isNotEmpty;
}

/// The eraser: the ink within its ring goes, cut out of the strokes it crosses (the Eraser:
/// each part left a stroke of its own) or with the whole strokes it touches (the Object
/// Eraser); one undo step per touch.
class PdfEraser implements InkErase {
  PdfEraser(this._document, this._layout, this._kind);

  final PdfDocument Function() _document;
  final PdfLayout Function() _layout;
  final EraserKind Function() _kind;

  @override
  void begin() => _document().begin();

  @override
  void at(CanvasPoint point, double radius) {
    final document = _document(), layout = _layout();
    if (!document.isInteracting) return;
    final at = Offset(point.x, point.y);
    for (final page in layout.pagesIn(Rect.fromCircle(center: at, radius: radius))) {
      final ink = document.inkOn(page);
      if (ink == null || ink.isEmpty) continue;
      final origin = layout.pages[page].topLeft, local = at - origin;
      final here = CanvasPoint(local.dx, local.dy), whole = _kind() == EraserKind.stroke;
      var changed = false;
      final kept = <PdfInk>[];
      for (final s in ink) {
        if (!strokeBounds(s).inflate(radius).contains(local)) {
          kept.add(s);
        } else if (whole) {
          final hit = InkGeometry.distanceToStroke(here, s.stroke) <= radius + s.stroke.width / 2;
          if (!hit) kept.add(s);
          changed |= hit;
        } else if (cutAround(s.stroke.points, local.dx, local.dy, radius + s.stroke.width / 2)
            case final parts?) {
          kept.addAll([for (final part in parts) _part(s, part)]);
          changed = true;
        } else {
          kept.add(s);
        }
      }
      if (changed) document.update(page, kept);
    }
  }

  @override
  void end({required bool commit}) => _document().end(commit: commit);

  /// What is left of [ink]: a stroke of its own, as written.
  static PdfInk _part(PdfInk ink, Float64List points) {
    final s = ink.stroke;
    return PdfInk(
      newInkId(),
      InkStroke(tool: s.tool, color: s.color, width: s.width, points: points, recorded: s.recorded),
      argb: ink.argb,
      opacity: ink.opacity,
    );
  }
}

/// The page under [at] (view points), or the nearest one in the gap between two.
int nearestPage(PdfLayout layout, Offset at) {
  final page = layout.pageAt(at.dy);
  if (page + 1 >= layout.count) return page;
  final above = layout.pages[page], below = layout.pages[page + 1];
  return at.dy > above.bottom && below.top - at.dy < at.dy - above.bottom ? page + 1 : page;
}

/// The selected strokes' bounds in view points; null when none is selected.
Rect? selectionBounds(PdfDocument document, PdfLayout layout, PdfTools tools) {
  Rect? all;
  for (final MapEntry(key: page, value: ids) in tools.selected.entries) {
    final ink = document.inkOn(page);
    if (ink == null || page >= layout.count) continue;
    final origin = layout.pages[page].topLeft;
    for (final s in ink) {
      if (!ids.contains(s.id)) continue;
      final b = strokeBounds(s).shift(origin);
      all = all == null ? b : all.expandToInclude(b);
    }
  }
  return all;
}

/// The lasso: drawn around strokes, it selects those mostly inside on the page where it
/// started (strokes on another page it reaches stay out: a selection moves on one page);
/// a touch starting in the selection drags it about its page (one undo step), elsewhere it
/// starts a new lasso.
class PdfLasso implements InkErase {
  PdfLasso(this._document, this._layout, this._tools);

  final PdfDocument Function() _document;
  final PdfLayout Function() _layout;
  final PdfTools _tools;

  bool? _moving;
  final _points = <Offset>[];
  Offset _start = Offset.zero;
  Map<int, List<PdfInk>> _from = const {};

  @override
  void begin() {
    _moving = null;
    _points.clear();
  }

  @override
  void at(CanvasPoint point, double radius) {
    final at = Offset(point.x, point.y), document = _document(), layout = _layout();
    if (_moving == null) {
      final bounds = selectionBounds(document, layout, _tools);
      _moving = bounds != null && document.canEdit && bounds.inflate(radius).contains(at);
      if (_moving!) {
        _start = at;
        _from = {for (final page in _tools.selected.keys) page: ?document.inkOn(page)};
        document.begin();
      } else {
        _tools.clearSelection();
      }
    }
    if (!_moving!) {
      _points.add(at);
      _tools.lasso = List.of(_points);
      return;
    }
    for (final MapEntry(key: page, value: ink) in _from.entries) {
      final ids = _tools.selected[page] ?? const {};
      document.update(page, _moved(ink, ids, _within(layout, page, ink, ids, at - _start)));
    }
  }

  /// [delta] cut so the selected strokes stay on their page.
  static Offset _within(PdfLayout layout, int page, List<PdfInk> ink, Set<String> ids, Offset delta) {
    Rect? b;
    for (final s in ink) {
      if (ids.contains(s.id)) b = b == null ? strokeBounds(s) : b.expandToInclude(strokeBounds(s));
    }
    if (b == null) return delta;
    final size = layout.pages[page].size;
    double axis(double d, double low, double high, double side) =>
        high - low >= side ? 0 : d.clamp(-low, side - high).toDouble();
    return Offset(axis(delta.dx, b.left, b.right, size.width), axis(delta.dy, b.top, b.bottom, size.height));
  }

  static List<PdfInk> _moved(List<PdfInk> ink, Set<String> ids, Offset delta) => [
    for (final s in ink)
      if (!ids.contains(s.id) || delta == Offset.zero) s else _shift(s, delta),
  ];

  static PdfInk _shift(PdfInk ink, Offset delta) {
    final s = ink.stroke, p = Float64List.fromList(s.points);
    for (var i = 0; i + 1 < p.length; i += 3) {
      p[i] += delta.dx;
      p[i + 1] += delta.dy;
    }
    return PdfInk(
      ink.id,
      InkStroke(tool: s.tool, color: s.color, width: s.width, points: p, recorded: s.recorded),
      argb: ink.argb,
      opacity: ink.opacity,
    );
  }

  @override
  void end({required bool commit}) {
    final moving = _moving;
    _moving = null;
    if (moving == true) return _document().end(commit: commit);
    _tools.lasso = null;
    if (moving == false && commit && _points.length > 2) _tools.selected = _inside(_points);
  }

  /// The strokes mostly inside [lasso] (6 points in 10, a few sampled along long ones) on
  /// the page where it started.
  Map<int, Set<String>> _inside(List<Offset> lasso) {
    final document = _document(), layout = _layout();
    final area = lasso
        .skip(1)
        .fold(Rect.fromPoints(lasso.first, lasso.first), (r, p) => r.expandToInclude(Rect.fromPoints(p, p)));
    final selected = <int, Set<String>>{};
    final polygon = [for (final p in lasso) CanvasPoint(p.dx, p.dy)];
    final start = nearestPage(layout, lasso.first);
    for (final page in layout.pagesIn(area)) {
      if (page != start) continue;
      final ink = document.inkOn(page);
      if (ink == null) continue;
      final origin = layout.pages[page].topLeft;
      for (final s in ink) {
        if (!strokeBounds(s).shift(origin).overlaps(area)) continue;
        if (mostlyInside(s.stroke.points, polygon, dx: origin.dx, dy: origin.dy)) {
          (selected[page] ??= {}).add(s.id);
        }
      }
    }
    return selected;
  }
}

/// The selected strokes taken away, as one undo step.
void deleteSelection(PdfDocument document, PdfTools tools) {
  document.change({
    for (final MapEntry(key: page, value: ids) in tools.selected.entries)
      if (document.inkOn(page) case final ink?)
        page: [
          for (final s in ink)
            if (!ids.contains(s.id)) s,
        ],
  });
  tools.clearSelection();
}

/// The selected strokes in [color] ([argb] as drawn on the white page), as one undo step.
void recolorSelection(PdfDocument document, PdfTools tools, CanvasColor? color, int argb) {
  document.change({
    for (final MapEntry(key: page, value: ids) in tools.selected.entries)
      if (document.inkOn(page) case final ink?)
        page: [
          for (final s in ink)
            if (ids.contains(s.id))
              PdfInk(s.id, s.stroke.withColor(color), argb: argb, opacity: s.opacity)
            else
              s,
        ],
  });
}
