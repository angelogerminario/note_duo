import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../editor/editor.dart' show toolbarCover, toolbarEdges;
import '../../surface/board_viewport.dart';
import '../../surface/viewport_glide.dart';
import '../document/canvas_document.dart';
import 'board_selection.dart';

/// Text this small on the screen (points) is too small to type in: editing a card zooms in.
const tinyText = 9.0;

/// How big that zoom makes the text: just readable (iOS's smallest text style), no more.
const readableText = 11.0;

/// Room kept around a revealed caret, on the screen.
const revealMargin = EdgeInsets.symmetric(horizontal: 16, vertical: 24);

/// The view, from [from], that shows [rect] (in screen points at [from]) inside [visible] (the
/// part of the board not under the keyboard), moving as little as it can. When [textSize] (the
/// card's text, in canvas points) is given and is tiny on the screen, it zooms in around
/// [rect] to [readableText] first. [card] (also at [from]): kept whole across when it fits.
BoardView revealTarget(BoardView from, Rect rect, Rect visible, {double? textSize, Rect? card}) {
  var (:scale, :offset) = from;
  var caret = rect;
  if (textSize != null && textSize * scale < tinyText) {
    final factor = readableText / (textSize * scale);
    final focal = rect.center;
    Rect zoom(Rect r) =>
        Rect.fromPoints(focal + (r.topLeft - focal) * factor, focal + (r.bottomRight - focal) * factor);
    scale *= factor;
    offset = focal + (offset - focal) * factor;
    caret = zoom(caret);
    if (card != null) card = zoom(card);
  }
  final inner = revealMargin.deflateRect(visible);
  var dy = 0.0, dx = 0.0;
  if (caret.bottom > inner.bottom) dy = inner.bottom - caret.bottom;
  if (caret.top + dy < inner.top) dy = inner.top - caret.top;
  final across = card != null && card.width <= inner.width ? card : caret;
  if (across.right > inner.right) dx = inner.right - across.right;
  if (across.left + dx < inner.left) dx = inner.left - across.left;
  return (scale: scale, offset: offset + Offset(dx, dy));
}

/// Catches `showOnScreen` from inside it (a card's editor showing its caret, as text fields
/// do) and gives [onReveal] the rectangle in its own points; nothing above it scrolls.
class RevealHost extends SingleChildRenderObjectWidget {
  const RevealHost({super.key, required this.onReveal, super.child});

  final ValueChanged<Rect> onReveal;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRevealHost(onReveal);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderRevealHost).onReveal = onReveal;
}

class _RenderRevealHost extends RenderProxyBox {
  _RenderRevealHost(this.onReveal);

  ValueChanged<Rect> onReveal;

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    final from = descendant ?? this;
    onReveal(MatrixUtils.transformRect(from.getTransformTo(this), rect ?? from.paintBounds));
  }
}

/// The board's side of a reveal: what the editing layer asks to see (a card's caret as it's typed, a
/// label's field) glides above the keyboard and the editor's toolbar, moving the board as little as
/// it can. Only the first reveal of a card's editing may zoom, and only when its text is tiny on the
/// screen (to [readableText], not 100 %); a pinch made while typing stays (internal 414).
mixin BoardReveal<T extends StatefulWidget> on State<T>, TickerProvider {
  CanvasDocument get document;
  BoardState get board;
  BoardViewport get viewport;
  Size get boardSize;

  late final glide = ViewportGlide(viewport, this);

  /// The card whose editing has been revealed once since [revealAnew].
  String? _revealed;

  /// A card's editing begins: its first reveal may zoom.
  void revealAnew() => _revealed = null;

  void reveal(Rect rect) {
    if (!mounted || boardSize.isEmpty) return;
    final id = board.editing;
    final node = id == null ? null : document.doc?.node(id);
    final first = id != null && _revealed != id;
    if (id != null) _revealed = id;
    final now = (scale: viewport.scale, offset: viewport.offset), to = glide.destination;
    // Where things will be once the board is where it's going.
    Offset move(Offset p) => (p - now.offset) / now.scale * to.scale + to.offset;
    Rect at(Rect r) => Rect.fromPoints(move(r.topLeft), move(r.bottomRight));
    final frame = node?.frame;
    final card = frame == null
        ? null
        : at(
            Rect.fromPoints(
              viewport.toScreen(Offset(frame.left, frame.top)),
              viewport.toScreen(Offset(frame.right, frame.bottom)),
            ),
          );
    final typed = switch (node?.content) {
      TextContent() || FileContent() => true,
      _ => false,
    };
    glide.to(
      revealTarget(
        to,
        at(rect),
        visibleBoard(),
        textSize: first && typed ? context.tokens.editor.body.fontSize : null,
        card: card,
      ),
    );
  }

  /// The keyboard rose while a web card's page is used (for a field in it, which only the
  /// page knows): the card's top glides above it.
  void revealPage() {
    final id = board.editing;
    final node = id == null ? null : document.doc?.node(id);
    if (node == null || node.content is! LinkContent || !mounted) return;
    final frame = node.frame, s = viewport.scale;
    final top = viewport.toScreen(Offset(frame.left, frame.top));
    reveal(Rect.fromLTWH(top.dx, top.dy, frame.width * s, math.min(frame.height * s, 160)));
  }

  /// The part of the board not under the keyboard, the editor's toolbar or the status bar.
  Rect visibleBoard() {
    final box = context.findRenderObject() as RenderBox?;
    final top = box == null || !box.hasSize ? 0.0 : box.localToGlobal(Offset.zero).dy;
    final media = MediaQuery.of(context);
    final edited = board.editing != null;
    final cover = edited ? toolbarCover(context) : media.viewInsets.bottom;
    final first = math.max(0.0, media.padding.top - top) + (edited ? toolbarEdges(context).top : 0);
    return Rect.fromLTRB(
      0,
      first,
      boardSize.width,
      math.max(first + 1, math.min(boardSize.height, media.size.height - cover - top)),
    );
  }
}
