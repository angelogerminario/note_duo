import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import 'board_viewport.dart';

/// Room kept above and below a paper canvas's pages on the screen, in points.
const paperPadding = 16.0;

/// The desk seen on each side of a page across the view, so it shows that the page zooms.
const paperEdge = 6.0;

/// The most a page shown across the view is zoomed: about A4's real size on a Mac or an iPad.
const paperAcrossZoom = 2.0;

/// How far a paper canvas zooms out: 10 %, a column of small pages.
const paperLeastZoom = 0.1;

/// The least zoom on a paper canvas in a view of [size]: [paperLeastZoom], or less for a page
/// of [pageWidth] so wide that it is the zoom showing it across the view.
double paperMinScale(double pageWidth, Size size) =>
    math.max(BoardViewport.minScale, math.min(paperLeastZoom, size.width / pageWidth));

/// [offset] at [scale] moved so that [area] (the pages, and anything beside them) stays in a
/// view of [size] with [room] kept free on each side (the header, the keyboard): across, the
/// area is centred when it fits, else its sides come no further in than the room; down, its
/// top no lower than the room at the top and its bottom no higher than the room at the
/// bottom; shorter than the view, at the top.
Offset paperClamp(CanvasRect area, double scale, Offset offset, Size size, EdgeInsets room) {
  double axis(
    double start,
    double end,
    double view,
    double before,
    double after,
    double at, {
    required bool centre,
  }) {
    final low = view - after - end * scale, high = before - start * scale;
    if (low >= high) return centre ? (before + view - after - (start + end) * scale) / 2 : high;
    return at.clamp(low, high);
  }

  return Offset(
    axis(area.left, area.right, size.width, room.left, room.right, offset.dx, centre: true),
    axis(area.top, area.bottom, size.height, room.top, room.bottom, offset.dy, centre: false),
  );
}

/// A paper canvas's limits for [BoardViewport.limits], read from the board as it is now.
final class PaperLimits implements ViewLimits {
  PaperLimits(this._now);

  final ({CanvasPaper paper, CanvasRect area, Size size, EdgeInsets room})? Function() _now;

  @override
  double get minScale => switch (_now()) {
    final now? => paperMinScale(now.paper.width, now.size),
    null => BoardViewport.minScale,
  };

  @override
  Offset clamp(double scale, Offset offset) => switch (_now()) {
    final now? when !now.size.isEmpty => paperClamp(now.area, scale, offset, now.size, now.room),
    _ => offset,
  };
}
