import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import 'board_actions.dart';
import 'board_adds.dart';
import 'board_commands.dart';
import 'board_pulls.dart';
import 'board_selection.dart';

/// Editing a card in place on the board (CANVAS.md §3 "Editing a card"): a text card's text
/// as one undo step, a new text card dropped again when left empty, a double tap's meaning,
/// an arrow let go on the board.
mixin BoardEditing<T extends StatefulWidget> on State<T>, BoardActions<T> {
  /// The board's keyboard focus.
  FocusNode get boardFocus;

  void revealAnew();
  void revealPage();
  void endLabel();

  /// A text card added for editing: dropped again if it is left empty.
  String? _added;

  /// Whether a text card's typing is one undo step being made (`document.begin`).
  bool _typing = false;

  /// Edits card [id] in place: a text card's text (one undo step on the board when it ends),
  /// a note card's note (saved to the note), a web card's page (it takes touches).
  @override
  void edit(String id) {
    final node = document.doc?.node(id);
    if (node == null || !canEditCard(node) || document.isInteracting) return;
    if (node.content is TextContent) {
      if (!document.canEdit) return;
      document.begin();
      _typing = true;
    }
    revealAnew();
    board
      ..selection = CanvasSelection(nodes: {id})
      ..editing = id;
    WidgetsBinding.instance.addPostFrameCallback((_) => revealPage());
  }

  /// A new text card centered at [at], edited at once.
  @override
  void newText(CanvasPoint at) {
    final doc = document.doc;
    if (doc == null || !document.canEdit || document.isInteracting) return;
    final now = document.recordingNow, card = textCardAt(at);
    document.begin();
    _typing = true;
    document.update(doc.add(now == null ? card : card.withRecorded(now)));
    _added = card.id;
    revealAnew();
    board
      ..selection = CanvasSelection(nodes: {card.id})
      ..editing = card.id;
  }

  @override
  void focusBoard() => boardFocus.requestFocus();

  @override
  void endEditing() {
    endLabel();
    final id = board.editing;
    if (id == null) return;
    board.editing = null;
    final doc = document.doc;
    if (id == _added && doc != null && (doc.node(id)?.text ?? '').trim().isEmpty) {
      document.update(doc.remove(nodes: {id}));
      board.clear();
    }
    _added = null;
    if (_typing) document.end();
    _typing = false;
    boardFocus.requestFocus();
  }

  /// A double tap: a group's or an arrow's label, a card's editing (or opening), a new text
  /// card on the board.
  void doubleTapped(CanvasHit? hit, CanvasPoint at) {
    final node = hit is NodeHit ? document.doc?.node(hit.id) : null;
    switch (hit) {
      case NodeHit(:final id) when node?.isGroup ?? false:
        editLabel((id: id, group: true));
      case NodeHit(:final id) when node != null && canEditCard(node):
        edit(id);
      case NodeHit() when node != null:
        open(node);
      case EdgeHit(:final id):
        editLabel((id: id, group: false));
      case null:
        newText(at);
      default:
    }
  }

  // MARK: Arrows

  /// What letting go of a pulled arrow does: connects it, re-attaches it, or (dropped on the
  /// board) adds a connected text card there and edits it, all one undo step.
  void pulled(Pull pull) {
    final doc = document.doc;
    if (doc == null || !document.canEdit) return;
    final result = finishPull(doc, pull);
    if (result == null) return;
    final card = result.edit;
    if (card != null) {
      document.begin();
      _typing = true;
      document.update(result.doc);
      _added = card;
      revealAnew();
      board
        ..selection = result.select
        ..editing = card;
    } else if (document.apply((_) => result.doc)) {
      board.selection = result.select;
    }
  }
}
