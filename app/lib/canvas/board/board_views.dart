import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../surface/board_viewport.dart';
import '../../surface/viewport_glide.dart';
import '../cards/card_strip.dart' show StripGeometry;
import 'board_reveal.dart';

/// The least zoom a board opens at: its cards' text can be read (about 10 points), as many
/// cards beside each other as that allows.
const openingZoom = 0.6;

/// The view a board opens with: all of it where that is still [openingZoom] or more (at most
/// 100 %), else its top left corner, as far out as shows its width, but never below
/// [openingZoom]. A corner with no card in it: the card nearest to it. [room]: what the
/// title and the toolbar take of [size]. Null for an empty board.
BoardView? openingView(CanvasDoc doc, Size size, EdgeInsets room) {
  final bounds = doc.contentBounds;
  if (bounds == null) return null;
  final whole = BoardViewport.fitView(bounds, size, room);
  if (whole.scale >= openingZoom) return whole;
  final scale = ((size.width - room.horizontal) / bounds.width).clamp(openingZoom, 1.0);
  final inner = room.deflateRect(Offset.zero & size);
  double away(CanvasNode n) => n.frame.left - bounds.left + n.frame.top - bounds.top;
  final cards = doc.nodes.where((n) => !n.isGroup);
  final first = (cards.isEmpty ? doc.nodes : cards).reduce((a, b) => away(b) < away(a) ? b : a).frame;
  final seen = CanvasRect(bounds.left, bounds.top, inner.width / scale, inner.height / scale);
  final from = seen.intersects(first) ? bounds : first;
  return (scale: scale, offset: inner.topLeft - Offset(from.left, from.top) * scale);
}

/// The board's views as a whole: how it opens, all of it in one glide, a spot of it in the
/// middle (the map's tap).
mixin BoardViews<T extends StatefulWidget> on BoardReveal<T> {
  /// What the title, the toolbar and a margin take of the board, for all of it to show in the
  /// rest. Call [measureRoom] from build.
  EdgeInsets fitRoom = EdgeInsets.zero;

  void measureRoom(BuildContext context) {
    final safe = MediaQuery.paddingOf(context), place = PhoneToolbarPlace.of(context);
    // Groups' names grow up from their frames.
    final named = document.doc?.nodes.any((n) => StripGeometry.drawn(n, 1) != n.frame) ?? false;
    final strip = named ? StripGeometry.height : 0.0;
    if (place == null) {
      const bar = 16 + ToolbarMetrics.height + 16;
      fitRoom = safe + EdgeInsets.fromLTRB(48, math.max(48, 16 + strip), 48, bar);
      return;
    }
    final low = PhoneToolbarPlace.lowInset(context);
    final rail = place.upright ? 2 * place.sideInset(context) + ToolbarMetrics.height : 16.0;
    fitRoom = EdgeInsets.fromLTRB(
      place == PhoneToolbarPlace.left ? rail : 16,
      safe.top + 32 + strip, // clear of the title
      place == PhoneToolbarPlace.right ? rail : 16,
      low + (place.upright ? 0 : ToolbarMetrics.height + 16),
    );
  }

  /// Glides to [view]; at once with Reduce Motion.
  void showView(BoardView view) {
    if (context.reduceMotion) {
      glide.stop();
      viewport.set(view.scale, view.offset);
    } else {
      glide.to(view);
    }
  }

  /// Puts the canvas point [world] in the middle of the free part of the board, at this zoom.
  void showSpot(Offset world, {bool gliding = true}) {
    final scale = viewport.scale;
    final offset = fitRoom.deflateRect(Offset.zero & boardSize).center - world * scale;
    if (gliding) return showView((scale: scale, offset: offset));
    glide.stop();
    viewport.set(scale, offset);
  }
}
