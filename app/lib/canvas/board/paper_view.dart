import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../surface/paper_limits.dart';
import '../../surface/viewport_glide.dart' show BoardView;
import '../../workspace/workspace.dart' show BoardPlace;
import 'board_reveal.dart';

/// A paper canvas scrolls as a notebook and keeps its ink on the paper (CANVAS.md §4 "Paper"): the view stays
/// on the pages (centred across while a page fits, zoomed out to [paperLeastZoom]), a pan let go glides on,
/// and a stroke is cut at the pages' edges. An endless canvas is free as before.
mixin BoardPaper<T extends StatefulWidget> on State<T>, BoardReveal<T> {
  EdgeInsets _room = EdgeInsets.zero;
  Size _roomFor = Size.zero;

  /// Call from initState.
  void attachPaper() => viewport.limits = PaperLimits(_paperNow);

  ({CanvasPaper paper, CanvasRect area, Size size, EdgeInsets room})? _paperNow() {
    final doc = document.doc, paper = doc?.paper;
    if (doc == null || paper == null) return null;
    final content = doc.contentBounds;
    return (
      paper: paper,
      area: content == null ? paper.frame : paper.frame.union(content),
      size: boardSize,
      room: _room,
    );
  }

  /// [page] as wide as a view of [size] but for [paperEdge] on each side (at most at [paperAcrossZoom]), canvas height [y] (its
  /// top) under [room]'s top.
  static BoardView _across(CanvasRect page, Size size, EdgeInsets room, {double? y}) {
    final scale = math.min(math.max(size.width - 2 * paperEdge, 1) / page.width, paperAcrossZoom);
    return (
      scale: scale,
      offset: Offset(size.width / 2 - page.centerX * scale, room.top - (y ?? page.top) * scale),
    );
  }

  /// The page at the top of the view as wide as the view; null on an endless canvas.
  BoardView? pageAcross() {
    final paper = document.doc?.paper;
    if (paper == null || boardSize.isEmpty) return null;
    final top = viewport.toWorld(Offset(0, _room.top)).dy;
    return _across(paper.page(paper.pageAt(top + 1)), boardSize, _room);
  }

  /// The first view of [paper], during the first build: its first page across, or where its tab
  /// was left ([place]): at that zoom when it was zoomed in further than the page's width, else
  /// (the page's middle in the view's) with the page across this window, which may be another.
  void placePaper(CanvasPaper paper, Size size, BoardPlace? place) {
    final page = paper.page(0), across = _across(page, size, _room);
    if (place == null) return viewport.set(across.scale, across.offset, notify: false);
    final whole = (place.x - page.centerX).abs() < 0.5;
    final scale = whole ? across.scale : math.max(place.scale, across.scale);
    viewport.set(scale, size.center(Offset.zero) - Offset(place.x, place.y) * scale, notify: false);
  }

  /// Call from build: the room the header, the home indicator and the keyboard take. When it
  /// changed, the view settles back onto the pages; when the board's size did, it is there in
  /// this very frame, a page as wide as the view still so, the same line at the top.
  /// [bar]: what a phone's toolbar takes at the top or a side; a page can be moved clear of it.
  void paperRoom(BuildContext context, Size size, {EdgeInsets bar = EdgeInsets.zero}) {
    final padding = MediaQuery.paddingOf(context), keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final room = EdgeInsets.fromLTRB(
      bar.left,
      padding.top + paperPadding + bar.top,
      bar.right,
      math.max(keyboard, padding.bottom) + paperPadding,
    );
    if (room == _room && size == _roomFor) return;
    final before = _roomFor, beforeRoom = _room;
    _room = room;
    _roomFor = size;
    if (before.isEmpty) return;
    if (size == before || size.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => settlePaper());
      return;
    }
    final paper = document.doc?.paper;
    if (paper == null) return;
    final page = paper.page(0), to = glide.destination;
    final across = (to.scale / _across(page, before, beforeRoom).scale - 1).abs() < 0.002;
    final view = across ? _across(page, size, room, y: (beforeRoom.top - to.offset.dy) / to.scale) : to;
    glide.stop();
    viewport.set(view.scale, view.offset, notify: false);
    // Those who listen hear of it after the build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !glide.moving) viewport.set(viewport.scale, viewport.offset);
    });
  }

  /// Glides the view back inside the pages' limits (after an undo took pages away, the
  /// keyboard went down, the window changed).
  void settlePaper() {
    if (!mounted || document.doc?.paper == null || glide.moving) return;
    final to = viewport.limited(viewport.scale, viewport.offset);
    if (to.scale != viewport.scale || to.offset != viewport.offset) glide.to(to);
  }

  /// The parts of a stroke's [points] to keep: on a paper canvas, those on the pages.
  List<Float64List> onPaper(Float64List points) => switch (document.doc?.paper) {
    final paper? => paper.clip(points),
    null => [points],
  };

  /// The pages in view, in canvas points, for the stroke being drawn; null on an endless canvas.
  Path? pagesInView() {
    final paper = document.doc?.paper;
    if (paper == null || boardSize.isEmpty) return null;
    final seen = viewport.visibleWorld(boardSize), path = Path();
    for (var i = paper.pageAt(seen.top); i <= paper.pageAt(seen.bottom); i++) {
      final p = paper.page(i);
      path.addRect(Rect.fromLTWH(p.left, p.top, p.width, p.height));
    }
    return path;
  }
}
