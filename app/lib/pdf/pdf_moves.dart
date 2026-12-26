import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../surface/board_place.dart';
import '../surface/board_viewport.dart';
import '../surface/paper_limits.dart' show paperAcrossZoom, paperEdge;
import '../surface/viewport_glide.dart';
import '../workspace/workspace.dart' show BoardPlace;
import 'pdf_find.dart';
import 'pdf_layout.dart';

/// Where a PDF's view looks: how it opens, a page whole or across, the zoom's steps, the next
/// page, a match of the find bar; and the keys for them. A view that showed a whole page, or
/// one across, still does when its size changes (a window, a fold).
mixin PdfMoves<T extends StatefulWidget> on State<T>, TickerProvider {
  final viewport = BoardViewport();
  late final glide = ViewportGlide(viewport, this);

  /// The pages as laid out now.
  PdfLayout get layout;

  /// The page in the middle of the view.
  int get pageNow;

  Size viewSize = Size.zero;

  /// What the title and the toolbar take of the view.
  EdgeInsets room = EdgeInsets.zero;
  bool _placed = false;

  /// The most a whole page grows on a big screen.
  static const mostWhole = 3.0;

  void disposeMoves() {
    glide.dispose();
    viewport.dispose();
  }

  /// Page [page] whole in the room there is.
  BoardView whole(int page, [Size? size, EdgeInsets? within]) {
    final r = layout.pages[page], inner = (within ?? room).deflateRect(Offset.zero & (size ?? viewSize));
    final scale = math
        .min(inner.width / math.max(r.width, 1), inner.height / math.max(r.height, 1))
        .clamp(BoardViewport.minScale, mostWhole);
    return viewport.limited(scale, inner.center - r.center * scale);
  }

  /// Page [page] as wide as the view but for the desk's thin edge, as a paper's page is; its top
  /// under the title.
  BoardView across(int page, [Size? size, EdgeInsets? within]) {
    final r = layout.pages[page], width = (size ?? viewSize).width, top = (within ?? room).top;
    final scale = math.min(math.max(width - 2 * paperEdge, 1) / math.max(r.width, 1), paperAcrossZoom);
    return viewport.limited(scale, Offset(width / 2 - r.center.dx * scale, top - r.top * scale));
  }

  bool _at(BoardView view) => (viewport.scale / view.scale - 1).abs() < 0.002;

  /// Whether the zoom is the one that shows the page whole.
  bool get fitsWhole => layout.count > 0 && !viewSize.isEmpty && _at(whole(pageNow));

  /// The first view at [size]: [place] where the PDF was left in this tab, else [page], whole in a
  /// wide window, across a phone's screen. A new size after that keeps the page as it showed.
  void placeView(Size size, EdgeInsets newRoom, {required bool wide, BoardPlace? place, int page = 0}) {
    if (size.isEmpty || layout.count == 0) {
      viewSize = size;
      room = newRoom;
      return;
    }
    if (!_placed) {
      _placed = true;
      viewSize = size;
      room = newRoom;
      if (place != null) return _putBack(place, wide: wide);
      final at = page.clamp(0, layout.count - 1), view = wide ? whole(at) : across(at);
      return viewport.set(view.scale, view.offset, notify: false);
    }
    if (size == viewSize && newRoom == room) return;
    final at = pageNow, keepsAcross = _at(across(at));
    // Both at once (a page as wide as the view that fits it): across on a phone, whole in a window.
    final keepsWhole = _at(whole(at)) && (wide || !keepsAcross);
    final y = viewport.offset.dy;
    viewSize = size;
    room = newRoom;
    // In this frame, or the page would trail behind a side column that slides.
    if (keepsWhole) {
      final view = whole(at);
      viewport.set(view.scale, view.offset, notify: false);
    } else if (keepsAcross) {
      // The same line at the top.
      final view = across(at), top = (room.top - y) / viewport.scale;
      viewport.set(view.scale, Offset(view.offset.dx, room.top - top * view.scale), notify: false);
    } else {
      viewport.set(viewport.scale, viewport.offset, notify: false);
    }
    // Those who listen hear of it after the frame: nothing may be told while it builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && viewSize == size) viewport.set(viewport.scale, viewport.offset);
    });
  }

  /// Where its tab left it, in this window, which may be another: on a phone a page in the view's
  /// middle is across it (as `BoardPaper.placePaper`), in a wide window one left whole is whole
  /// again; else the zoom it had.
  void _putBack(BoardPlace place, {required bool wide}) {
    final page = layout.pageAt(place.y), r = layout.pages[page];
    final off = viewSize.center(Offset.zero) - room.deflateRect(Offset.zero & viewSize).center;
    final centred = (place.x - r.center.dx).abs() < 0.5;
    if (wide && centred && (place.y - r.center.dy - off.dy / place.scale).abs() < 0.5) {
      final view = whole(page);
      return viewport.set(view.scale, view.offset, notify: false);
    }
    final scale = centred && !wide ? across(page).scale : place.scale;
    showPlace(viewport, (x: place.x, y: place.y, scale: scale), viewSize, notify: false);
  }

  /// Glides to [view]; at once with Reduce Motion, or when it is many pages away (they would
  /// all be drawn on the way).
  void showView(BoardView view) {
    final far = (view.offset.dy / view.scale - viewport.offset.dy / viewport.scale).abs();
    if (context.reduceMotion || far * viewport.scale > 4 * viewSize.height) {
      glide.stop();
      viewport.set(view.scale, view.offset);
    } else {
      glide.to(view);
    }
  }

  /// Goes to page [page], [top] points down it, at this zoom (whole when pages show whole).
  void goToPage(int page, {double top = 0}) {
    if (layout.count == 0) return;
    final at = page.clamp(0, layout.count - 1);
    if (fitsWhole) return showView(whole(at));
    final scale = glide.destination.scale, y = layout.pages[at].top + math.max(0, top - 12);
    showView(viewport.limited(scale, Offset(viewport.offset.dx, room.top - y * scale)));
  }

  /// Zooms by [factor] around the middle of the view.
  void zoomBy(double factor) {
    final now = glide.destination, middle = room.deflateRect(Offset.zero & viewSize).center;
    final scale = viewport.limited(now.scale * factor, now.offset).scale;
    final world = (middle - now.offset) / now.scale;
    showView(viewport.limited(scale, middle - world * scale));
  }

  void showWhole() {
    if (layout.count > 0) showView(whole(pageNow));
  }

  /// A screenful on (1) or back (−1): the next page when pages show whole.
  void turn(int by) {
    if (layout.count == 0) return;
    if (fitsWhole) return goToPage(pageNow + by);
    scrollBy(by * 0.9 * room.deflateSize(viewSize).height);
  }

  void scrollBy(double down) {
    final now = glide.destination;
    showView(viewport.limited(now.scale, now.offset - Offset(0, down)));
  }

  // A pan or a pinch: fingers, the Pencil and the mouse scroll and zoom.
  Offset _focal = Offset.zero;
  double _pinch = 1;

  void scaleStart(ScaleStartDetails d) {
    viewport.hold();
    _focal = d.localFocalPoint;
    _pinch = 1;
  }

  void scaleUpdate(ScaleUpdateDetails d) {
    viewport.gesture(_focal, d.localFocalPoint, d.scale / _pinch);
    _focal = d.localFocalPoint;
    _pinch = d.scale;
  }

  Offset? doubleTapAt;

  /// A double tap zooms in on the point, or back to the page across the view.
  void doubleTap() {
    final at = doubleTapAt;
    if (at == null || layout.count == 0) return;
    final wide = across(layout.pageAt(viewport.toWorld(at).dy));
    if (viewport.scale < wide.scale * 1.4) {
      viewport.zoomAround(at, wide.scale * 2.2 / viewport.scale);
    } else {
      final world = viewport.toWorld(at);
      viewport.set(wide.scale, Offset(wide.offset.dx, at.dy - world.dy * wide.scale));
    }
  }

  /// Brings [match] to the middle of what [within] leaves of the view, at this zoom, as near as the pages'
  /// ends let it.
  void showMatch(PdfMatch match, EdgeInsets within) {
    final page = layout.pages[match.page], b = match.boxes, scale = glide.destination.scale;
    final box = Rect.fromLTRB(b[0], b[1], b[2], b[3]).shift(page.topLeft);
    final inner = within.deflateRect(Offset.zero & viewSize);
    showView(viewport.limited(scale, inner.center - box.center * scale));
  }

  /// The keys that read: ⌘+, ⌘−, ⌘0 (the whole page), Page Down and Up, Space, the arrows, Home
  /// and End.
  Map<ShortcutActivator, VoidCallback> get readingKeys => {
    for (final meta in [true, false]) ...{
      for (final shift in [false, true])
        SingleActivator(LogicalKeyboardKey.equal, meta: meta, control: !meta, shift: shift): () =>
            zoomBy(1.25),
      SingleActivator(LogicalKeyboardKey.numpadAdd, meta: meta, control: !meta): () => zoomBy(1.25),
      SingleActivator(LogicalKeyboardKey.minus, meta: meta, control: !meta): () => zoomBy(0.8),
      SingleActivator(LogicalKeyboardKey.numpadSubtract, meta: meta, control: !meta): () => zoomBy(0.8),
      SingleActivator(LogicalKeyboardKey.digit0, meta: meta, control: !meta): showWhole,
    },
    const SingleActivator(LogicalKeyboardKey.pageDown): () => turn(1),
    const SingleActivator(LogicalKeyboardKey.pageUp): () => turn(-1),
    const SingleActivator(LogicalKeyboardKey.space): () => turn(1),
    const SingleActivator(LogicalKeyboardKey.space, shift: true): () => turn(-1),
    const SingleActivator(LogicalKeyboardKey.arrowRight): () => goToPage(pageNow + 1),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): () => goToPage(pageNow - 1),
    const SingleActivator(LogicalKeyboardKey.arrowDown): () => scrollBy(64),
    const SingleActivator(LogicalKeyboardKey.arrowUp): () => scrollBy(-64),
    const SingleActivator(LogicalKeyboardKey.home): () => goToPage(0),
    const SingleActivator(LogicalKeyboardKey.end): () => goToPage(layout.count - 1),
  };
}
