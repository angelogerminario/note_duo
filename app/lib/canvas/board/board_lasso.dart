import 'package:json_canvas/json_canvas.dart';

import '../../ink/ink_input.dart';
import '../document/canvas_document.dart';
import 'board_drags.dart';
import 'board_edits.dart';
import 'board_press.dart';
import 'board_selection.dart';

/// The lasso on a board (CANVAS.md §3 "Lasso"), as on a PDF's pages: drawn around cards and
/// ink, it selects what is mostly inside (on paper, only what is on the page where it
/// started); started inside the selection's box, it moves the selection (one undo step, no
/// snapping: ink is placed by hand). The toolbar then shows the selection's page.
class BoardLasso implements InkErase {
  BoardLasso(this._document, this._board, this._visible);

  final CanvasDocument Function() _document;
  final BoardState Function() _board;
  final CanvasRect Function() _visible;

  bool? _moving;
  MoveDrag? _move;
  CanvasPoint _start = CanvasPoint.zero;
  final _points = <CanvasPoint>[];

  @override
  void begin() {
    _moving = null;
    _move = null;
    _points.clear();
  }

  @override
  void at(CanvasPoint point, double radius) {
    final document = _document(), board = _board(), doc = document.doc;
    if (doc == null) return;
    if (_moving == null) {
      final box = board.selection.boundsOn(doc);
      if (document.canEdit && box != null && box.inset(-radius, -radius).contains(point)) {
        _start = point;
        _move = BoardEdits(document, board).move(doc, _visible(), copying: false);
      } else {
        board.clear();
      }
      _moving = _move != null;
    }
    if (_move case final m?) {
      final next = moveBy(
        m.start,
        m.ids,
        m.box,
        point.x - _start.x,
        point.y - _start.y,
        others: const [],
        tolerance: 0,
        grid: null,
      );
      document.update(next.doc);
      return;
    }
    _points.add(point);
    board.lasso = List.unmodifiable(_points);
  }

  @override
  void end({required bool commit}) {
    final move = _move, board = _board(), document = _document();
    _move = null;
    _moving = null;
    if (move != null) return BoardEdits(document, board).end(move, cancelled: !commit);
    board.lasso = null;
    final doc = document.doc;
    if (!commit || doc == null || _points.length < 3) return;
    final pick = doc.onPageOf(doc.pickInside(_points), _points.first);
    board.selection = CanvasSelection(nodes: pick.nodes, strokes: pick.strokes).whole(doc);
  }
}
