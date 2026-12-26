import 'package:obsidian_md/obsidian_md.dart';

import '../editor/editor.dart';

/// A board's changes as edits of the note's open [document] (FILE_FORMATS.md "Kanban boards"):
/// each one undo step, saved as typing is. A card or lane given is looked up in the note as it
/// is now; one changed meanwhile (a sync, another tab) is left alone.
class BoardEdits {
  BoardEdits(this.document);

  final NoteDocument document;

  String get text => document.doc.text;

  KanbanBoard get board => parseKanban(text);

  bool get canEdit => document.canEdit;

  /// The lane [lane] is now (its heading where it was, the same title), or null.
  KanbanLane? laneNow(KanbanBoard board, KanbanLane lane) {
    for (final l in board.lanes) {
      if (l.heading == lane.heading && l.title == lane.title) return l;
    }
    return null;
  }

  bool _hasCard(KanbanBoard board, KanbanCard card) =>
      board.laneOf(card) != null || (board.archive?.cards.contains(card) ?? false);

  void _apply(List<TextEdit> edits) {
    final text = this.text;
    final edit = EditResult(edits, SourceRange.at(0)).coalesced(text);
    if (edit == null) return;
    final end = edit.range.start + edit.replacement.length;
    document.apply(DocEdit(edit.range.start, edit.range.end, edit.replacement, TextSel.collapsed(end)));
  }

  /// A new card at [lane]'s end (its start when [first], or when the board prepends).
  void addCard(KanbanLane lane, String cardText, {bool first = false}) {
    final board = this.board;
    if (laneNow(board, lane) case final now?) {
      _apply([addKanbanCard(text, board, now, cardText, first: first)]);
    }
  }

  void editCard(KanbanCard card, String cardText) {
    if (_hasCard(board, card)) _apply([editKanbanCard(text, card, cardText)]);
  }

  void checkCard(KanbanCard card, bool checked) {
    if (_hasCard(board, card)) _apply([checkKanbanCard(card, checked)]);
  }

  void deleteCard(KanbanCard card) {
    if (_hasCard(board, card)) _apply([deleteKanbanCard(card)]);
  }

  void archiveCard(KanbanCard card) {
    final board = this.board;
    if (board.laneOf(card) != null) _apply(archiveKanbanCard(text, board, card));
  }

  /// Moves [card] to [lane], at [index] among its other cards.
  void moveCard(KanbanCard card, KanbanLane lane, int index) {
    final board = this.board;
    final to = laneNow(board, lane);
    if (to == null || board.laneOf(card) == null) return;
    if (moveKanbanCard(text, board, card, to, index) case final edits?) _apply(edits);
  }

  void addLane(String title) => _apply([addKanbanLane(text, board, title)]);

  void renameLane(KanbanLane lane, String title) {
    if (laneNow(board, lane) case final now?) _apply([renameKanbanLane(text, now, title)]);
  }

  /// Moves [lane] to [index] among the others.
  void moveLane(KanbanLane lane, int index) {
    final board = this.board;
    final now = laneNow(board, lane);
    if (now == null) return;
    if (moveKanbanLane(text, board, now, index) case final edits?) _apply(edits);
  }

  void deleteLane(KanbanLane lane) {
    if (laneNow(board, lane) case final now?) _apply([deleteKanbanLane(now)]);
  }
}
