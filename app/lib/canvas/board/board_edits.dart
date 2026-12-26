import 'package:json_canvas/json_canvas.dart';

import '../document/canvas_document.dart';
import 'board_commands.dart';
import 'board_drags.dart';
import 'board_press.dart';
import 'board_selection.dart';

/// The moves and resizes a board's drags make: a change of the document each, begun as the drag
/// starts and ended (or cancelled) with it. Selected strokes are taken out of their drawings
/// into one of their own to be moved or resized, and join a drawing they are dropped near.
class BoardEdits {
  const BoardEdits(this.document, this.board);

  final CanvasDocument document;
  final BoardState board;

  /// A resize of the one selected card, group, drawing or stroke from its [corner].
  ResizeDrag resize(CanvasDoc doc, int corner, CanvasRect visible) {
    final base = board.selection;
    document.begin();
    final (start, detached) = _detach(doc, base);
    final id = detached ?? base.nodes.single;
    final others = snapTargets(start, start.movingSet({id}), visible);
    return ResizeDrag(start, id, corner, start.node(id)!.frame, others, base: base, detached: detached);
  }

  /// A move of the selection ([copying]: of copies of it, the originals left where they are);
  /// null when nothing selected can move.
  MoveDrag? move(CanvasDoc doc, CanvasRect visible, {required bool copying}) {
    final base = board.selection;
    document.begin();
    var start = doc;
    String? detached;
    if (copying) {
      final copy = doc.duplicate(base.nodes, dx: 0, dy: 0);
      start = copy.doc;
      final ids = copy.ids.toSet();
      if (start.copyStrokes(base.strokes) case final strokes?) {
        start = strokes.doc;
        ids.add(detached = strokes.id);
      }
      document.update(start);
      board.selection = CanvasSelection(nodes: ids);
    } else {
      (start, detached) = _detach(doc, base);
    }
    final selected = board.selection.nodes;
    final box = start.boundsOf(selected);
    if (box == null) {
      document.cancel();
      board.selection = base;
      return null;
    }
    final ids = start.movingSet(selected);
    return MoveDrag(start, ids, box, snapTargets(start, ids, visible), base: base, detached: detached);
  }

  /// The end of a move or a resize: strokes taken out join a drawing they were dropped near
  /// (else they stay a drawing of their own); cancelled, all goes back as it was.
  void end(EditDrag drag, {required bool cancelled}) {
    board.guides = const [];
    if (cancelled) {
      document.cancel();
      board.selection = drag.base;
      return;
    }
    final doc = document.doc;
    if (drag.detached case final id? when doc != null) {
      final joined = withStrokesJoined(doc, board.selection, id);
      if (!identical(joined.doc, doc)) document.update(joined.doc);
      board.selection = joined.selection;
    }
    document.end();
  }

  /// The selected strokes taken into a drawing of their own (selected in their place); the
  /// document as it was when no stroke is selected.
  (CanvasDoc, String?) _detach(CanvasDoc doc, CanvasSelection s) {
    final taken = withStrokesTaken(doc, s);
    if (taken.taken.isEmpty) return (doc, null);
    document.update(taken.doc);
    board.selection = taken.selection;
    return (taken.doc, taken.taken.single);
  }
}
