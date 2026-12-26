import 'dart:math' as math;

import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox;
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../ink/ink_tool.dart';
import '../../surface/board_viewport.dart';
import '../cards/card_strip.dart';
import '../cards/web_page.dart' show isWebAddress;
import 'board_grabs.dart' show labelFieldRect;
import 'board_selection.dart';
import 'far_layer.dart';

// A live card: the one selected note or web card takes its own touches, over the board in the editing
// layer, as the card being edited does: a drag scrolls the note or uses the page, a tap reaches it
// (in a note it puts the caret there). The board keeps its title strip, but for its buttons (a drag
// there moves the card), and its corner handles.

/// Whether [node], selected alone, is live: a note card or a web card with a web address.
bool isLive(CanvasNode node) => switch (node.content) {
  FileContent(:final path) => VaultPath(path).kind == VaultItemKind.note,
  LinkContent(:final url) => isWebAddress(url),
  _ => false,
};

/// The card shown in the editing layer: the one being edited, else the one selected live card
/// (with the select tool; not while a label is typed, nor from so far that it is a name).
String? liveCard(CanvasDoc? doc, BoardState board, double scale) {
  if (doc == null || board.labelEditing != null) return null;
  if (board.editing case final id?) return id;
  if (FarView.at(scale) == 1) return null;
  final s = board.selection;
  if (board.tool != CanvasTool.select || s.count != 1 || s.nodes.isEmpty) return null;
  final node = doc.node(s.nodes.single);
  return node != null && isLive(node) ? node.id : null;
}

/// [frame] on the screen.
Rect screenRectOf(CanvasRect frame, BoardViewport v) =>
    Rect.fromPoints(v.toScreen(Offset(frame.left, frame.top)), v.toScreen(Offset(frame.right, frame.bottom)));

/// How far a corner's hole reaches from it, on the screen.
const cornerHoleRadius = 20.0;

/// Where the board keeps its own input over [node] in the editing layer, on the screen: its
/// title strip but for the strip's buttons, and while it isn't being edited its corner
/// handles. None for a text card being edited.
List<Rect> liveHoles(CanvasNode node, BoardState board, BoardViewport v) {
  final f = node.frame, scale = v.scale;
  final rect = screenRectOf(f, v);
  return [
    if (stripTitleOf(node) != null)
      () {
        final h = StripGeometry.of(f, scale) * scale;
        final buttons = StripGeometry.buttons(node, live: true) * h;
        return Rect.fromLTWH(rect.left, rect.top, math.max(0, rect.width - buttons), h);
      }(),
    if (board.editing != node.id)
      for (final c in [rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft])
        Rect.fromCircle(center: c, radius: cornerHoleRadius),
  ];
}

/// Whether a pointer at [local] is the editing layer's (the live card's body, or the label
/// field being typed): the board leaves it alone.
bool layerTakes(CanvasDoc? doc, BoardState board, BoardViewport v, Offset local) {
  if (doc == null) return false;
  if (board.labelEditing case final target?) return labelFieldRect(doc, target, v)?.contains(local) ?? false;
  final id = liveCard(doc, board, v.scale);
  final node = id == null ? null : doc.node(id);
  if (node == null || !screenRectOf(board.overflow.frameOf(node), v).contains(local)) return false;
  return !liveHoles(node, board, v).any((hole) => hole.contains(local));
}

/// [child] taking no pointer inside [holes] (in its own coordinates): what is under it gets
/// them.
class HitHoles extends SingleChildRenderObjectWidget {
  const HitHoles({super.key, required this.holes, super.child});

  final List<Rect> holes;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHitHoles(holes);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderHitHoles).holes = holes;
}

class _RenderHitHoles extends RenderProxyBox {
  _RenderHitHoles(this.holes);

  List<Rect> holes;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !holes.any((hole) => hole.contains(position)) && super.hitTest(result, position: position);
}
