import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/ink_tool.dart';
import '../../surface/board_viewport.dart';
import '../document/canvas_document.dart';
import 'board_adds.dart';
import 'board_commands.dart';
import 'board_selection.dart';
import 'canvas_clipboard.dart';

/// What [BoardController] needs of the board on screen: its document, state and view, and
/// how editing a card or a label starts and ends there.
abstract interface class BoardView {
  CanvasDocument get document;
  BoardState get board;
  BoardViewport get viewport;
  Size get boardSize;
  CanvasClipboard get clipboard;

  /// What the title, the toolbar and a margin take of the board: all of it shows in the rest.
  EdgeInsets get fitRoom;

  /// On paper, the page at the top of the view as wide as the view; null on an endless canvas.
  ({double scale, Offset offset})? pageAcross();

  /// Glides to a view.
  void showView(({double scale, Offset offset}) view);

  /// Whether the board is still on screen (after the clipboard answers).
  bool get mounted;
  void endEditing();

  /// Gives the board the keys again (after a menu or a bar button took them).
  void focusBoard();
  void edit(String id);
  void newText(CanvasPoint at);
  void editLabel(LabelTarget target);
}

/// The board's commands, apart from how it is drawn: what the toolbar (its selection page too), the
/// board's menu and the keys do to the canvas, each change one undo step. A board's widgets reach
/// it as `BoardActions.commands`; it is tested with a fake [view] (internal 1261).
class BoardController {
  BoardController(this.view);

  final BoardView view;

  CanvasDocument get document => view.document;
  BoardState get board => view.board;
  BoardViewport get viewport => view.viewport;
  Size get boardSize => view.boardSize;

  CanvasPoint get viewCenter {
    final c = viewport.toWorld(boardSize.center(Offset.zero));
    return CanvasPoint(c.dx, c.dy);
  }

  CanvasRect get _visible {
    final r = viewport.visibleWorld(boardSize);
    return CanvasRect(r.left, r.top, r.width, r.height);
  }

  CanvasSelection get _selection => board.selection;

  /// [change] as one undo step, unless a card's text or a label is being typed.
  bool apply(CanvasDoc Function(CanvasDoc doc) change) {
    view
      ..endEditing()
      ..focusBoard();
    return document.apply(change);
  }

  // MARK: Cards

  /// The one card or group selected, if that is the selection.
  CanvasNode? get selectedNode {
    final selection = _selection;
    if (selection.count != 1 || selection.nodes.isEmpty) return null;
    return document.doc?.node(selection.nodes.single);
  }

  /// [node] added at once, selected.
  void add(CanvasNode node) {
    if (apply((doc) => doc.add(node))) board.selection = CanvasSelection(nodes: {node.id});
  }

  /// A group around the selection (or an empty one in the middle), its name typed at once.
  void group() {
    final doc = document.doc;
    if (doc == null) return;
    // A group holds whole nodes: the selected strokes go into a drawing of their own in it.
    final taken = withStrokesTaken(doc, _selection);
    final node = groupFor(taken.doc, taken.selection.nodes, viewCenter);
    if (!apply((_) => taken.doc.add(node))) return;
    board.selection = CanvasSelection(nodes: {node.id});
    view.editLabel((id: node.id, group: true));
  }

  // MARK: The selection

  void delete() {
    final s = _selection;
    if (s.isEmpty) return;
    if (apply((doc) => doc.removeStrokes(s.strokes).remove(nodes: s.nodes, edges: s.edges))) board.clear();
  }

  void selectAll() {
    if (document.doc case final doc?) board.selectAll(doc);
  }

  /// Esc: stop editing, then close the pen's panel, then select none, then back to the Select
  /// tool.
  void escape() {
    if (board.editing != null || board.labelEditing != null) return view.endEditing();
    if (board.styling != null) {
      board.styling = null; // the pen's panel closes, the pen stays
      return;
    }
    if (!board.selection.isEmpty) return board.clear();
    board.tool = CanvasTool.select;
  }

  /// Picks [tool] (editing ends: a drawing tool draws over everything).
  void selectTool(CanvasTool tool) {
    if (tool.isDrawing) view.endEditing();
    board.tool = tool;
    view.focusBoard();
  }

  /// ↩: edits the one selected card, renames the selected group, or types the one selected
  /// arrow's label.
  void editSelected() {
    final s = board.selection;
    if (s.count == 1 && s.edges.length == 1) return view.editLabel((id: s.edges.single, group: false));
    final node = selectedNode;
    if (node == null) return;
    if (node.isGroup) return view.editLabel((id: node.id, group: true));
    if (canEditCard(node)) view.edit(node.id);
  }

  /// Zooms by [factor] around the middle of the view (⌘+, ⌘−).
  void zoomBy(double factor) => viewport.zoomAround(boardSize.center(Offset.zero), factor);

  /// Copies of the selected cards and strokes, a grid step away (copied strokes join a drawing
  /// they land near).
  void duplicate() {
    final s = _selection;
    final doc = document.doc;
    if (doc == null || (s.nodes.isEmpty && s.strokes.isEmpty)) return;
    final copy = s.nodes.isEmpty ? (doc: doc, ids: const <String>[]) : doc.duplicate(s.nodes);
    var next = (doc: copy.doc, selection: CanvasSelection(nodes: copy.ids.toSet()));
    const step = CanvasMetrics.grid;
    if (next.doc.copyStrokes(s.strokes, dx: step, dy: step) case final strokes?) {
      final withCopy = CanvasSelection(nodes: {...next.selection.nodes, strokes.id});
      next = withStrokesJoined(strokes.doc, withCopy, strokes.id);
    }
    if (apply((_) => next.doc)) board.selection = next.selection;
  }

  void setColor(CanvasColor? color) {
    final s = _selection;
    apply((doc) => doc.setStrokeColor(s.strokes, color).setColor(color, nodes: s.nodes, edges: s.edges));
  }

  void setDirection(CanvasEdgeDirection direction) {
    final edges = _selection.edges;
    apply((doc) => withDirection(doc, edges, direction));
  }

  /// Lines the selection up: each stroke on its own, in a drawing of its own.
  void align(CanvasAlignment alignment) =>
      _applyToNodes((doc, nodes) => doc.align(nodes, alignment), each: true);

  void toFront() => _applyToNodes((doc, nodes) => doc.bringToFront(nodes));

  void toBack() => _applyToNodes((doc, nodes) => doc.sendToBack(nodes));

  /// Moves the selection by a key press: 1 point, a grid step with ⇧ (strokes as a drag
  /// moves them: back in a drawing they end near).
  void nudge(double dx, double dy) {
    final s = _selection;
    if (s.nodes.isNotEmpty || s.strokes.isNotEmpty) {
      _applyToNodes((doc, nodes) => nudged(doc, nodes, dx, dy), join: true);
    }
  }

  /// [change] to the selected nodes as one undo step, the selected strokes taken out of their
  /// drawings for it (`withStrokesTaken`; [join]: then joined to a drawing they end near).
  void _applyToNodes(
    CanvasDoc Function(CanvasDoc doc, Set<String> nodes) change, {
    bool each = false,
    bool join = false,
  }) {
    final s = _selection;
    CanvasSelection? after;
    final changed = apply((doc) {
      final taken = withStrokesTaken(doc, s, each: each);
      var next = (doc: change(taken.doc, taken.selection.nodes), selection: taken.selection);
      if (join) {
        for (final id in taken.taken) {
          next = withStrokesJoined(next.doc, next.selection, id);
        }
      }
      after = next.selection;
      return next.doc;
    });
    final selection = after;
    if (changed && selection != null) board.selection = selection;
  }

  // MARK: Clipboard

  Future<void> copy() async {
    final doc = document.doc;
    if (doc == null) return;
    // Strokes are copied as a drawing of their own.
    final taken = withStrokesTaken(doc, _selection);
    final ids = taken.selection.nodes;
    if (ids.isEmpty) return;
    await view.clipboard.copy(taken.doc.fragment(taken.doc.movingSet(ids)));
  }

  Future<void> cut() async {
    await copy();
    if (view.mounted) delete();
  }

  /// Copied cards, or text as a text card (a web address as a web card), at [at] or in the
  /// middle of the view.
  Future<void> paste({CanvasPoint? at}) async {
    final pasted = await view.clipboard.read();
    final doc = document.doc;
    if (pasted == null || doc == null || !view.mounted || !document.canEdit) return;
    switch (pasted) {
      case FragmentPaste(:final fragment):
        final r = pasteFragment(doc, fragment, at: at, visible: _visible);
        if (r != null && apply((_) => r.doc)) board.selection = CanvasSelection(nodes: r.ids.toSet());
      case TextPaste(:final text):
        add(pastedTextCard(text, at ?? viewCenter));
    }
  }

  // MARK: The view

  /// All of the board; on paper, the page across the view.
  void zoomToFit() {
    if (view.pageAcross() case final across?) return view.showView(across);
    if (document.doc?.contentBounds case final bounds?) _showWhole(bounds);
  }

  void zoomToSelection() {
    final doc = document.doc;
    if (doc == null) return;
    final bounds = unionOf([
      ?doc.boundsOf({..._selection.nodes, ..._edgeEnds(doc)}),
      ?doc.strokeBoundsOf(_selection.strokes),
    ]);
    bounds == null ? zoomToFit() : _showWhole(bounds);
  }

  void _showWhole(CanvasRect rect) => view.showView(BoardViewport.fitView(rect, boardSize, view.fitRoom));

  Set<String> _edgeEnds(CanvasDoc doc) => {
    for (final e in doc.edges)
      if (_selection.edges.contains(e.id)) ...[e.fromNode, e.toNode],
  };

  // MARK: Keys

  /// The board's keys (off while a card's text, a label or the pen panel's hex field is
  /// typed: the field's own).
  Map<ShortcutActivator, VoidCallback> get keys => {
    const SingleActivator(LogicalKeyboardKey.escape): escape,
    if (board.editing == null && board.labelEditing == null && !board.typing) ...{
      const SingleActivator(LogicalKeyboardKey.backspace): delete,
      const SingleActivator(LogicalKeyboardKey.delete): delete,
      const SingleActivator(LogicalKeyboardKey.keyY, control: true): document.redo,
      for (final meta in [true, false]) ...{
        SingleActivator(LogicalKeyboardKey.keyZ, meta: meta, control: !meta): document.undo,
        SingleActivator(LogicalKeyboardKey.keyZ, meta: meta, control: !meta, shift: true): document.redo,
        SingleActivator(LogicalKeyboardKey.keyA, meta: meta, control: !meta): selectAll,
        SingleActivator(LogicalKeyboardKey.keyD, meta: meta, control: !meta): duplicate,
        SingleActivator(LogicalKeyboardKey.keyC, meta: meta, control: !meta): () => unawaited(copy()),
        SingleActivator(LogicalKeyboardKey.keyX, meta: meta, control: !meta): () => unawaited(cut()),
        SingleActivator(LogicalKeyboardKey.keyV, meta: meta, control: !meta): () => unawaited(paste()),
      },
      for (final shift in [false, true]) ...{
        SingleActivator(LogicalKeyboardKey.arrowUp, shift: shift): () => nudge(0, -_step(shift)),
        SingleActivator(LogicalKeyboardKey.arrowDown, shift: shift): () => nudge(0, _step(shift)),
        SingleActivator(LogicalKeyboardKey.arrowLeft, shift: shift): () => nudge(-_step(shift), 0),
        SingleActivator(LogicalKeyboardKey.arrowRight, shift: shift): () => nudge(_step(shift), 0),
      },
      const SingleActivator(LogicalKeyboardKey.digit1, shift: true): zoomToFit,
      const SingleActivator(LogicalKeyboardKey.digit2, shift: true): zoomToSelection,
      for (final meta in [true, false]) ...{
        SingleActivator(LogicalKeyboardKey.equal, meta: meta, control: !meta): () => zoomBy(1.25),
        SingleActivator(LogicalKeyboardKey.equal, meta: meta, control: !meta, shift: true): () =>
            zoomBy(1.25),
        SingleActivator(LogicalKeyboardKey.minus, meta: meta, control: !meta): () => zoomBy(0.8),
        SingleActivator(LogicalKeyboardKey.digit0, meta: meta, control: !meta): () =>
            zoomBy(1 / viewport.scale),
      },
      const SingleActivator(LogicalKeyboardKey.enter): editSelected,
      if (document.canEdit) ...{
        const SingleActivator(LogicalKeyboardKey.keyV): () => selectTool(CanvasTool.select),
        const SingleActivator(LogicalKeyboardKey.keyL): () => selectTool(CanvasTool.lasso),
        const SingleActivator(LogicalKeyboardKey.keyP): () => selectTool(CanvasTool.pen),
        const SingleActivator(LogicalKeyboardKey.keyH): () => selectTool(CanvasTool.marker),
        const SingleActivator(LogicalKeyboardKey.keyS): () => selectTool(CanvasTool.shapes),
        const SingleActivator(LogicalKeyboardKey.keyE): () => selectTool(CanvasTool.eraser),
        const SingleActivator(LogicalKeyboardKey.keyT): () => view.newText(viewCenter),
        if (board.selection.nodes.isNotEmpty) const SingleActivator(LogicalKeyboardKey.keyG): group,
      },
    },
  };

  static double _step(bool shift) => shift ? CanvasMetrics.grid : 1;
}
