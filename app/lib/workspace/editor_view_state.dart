import 'package:obsidian_md/obsidian_md.dart';

/// Where a canvas was left: the canvas point at the middle of the view and the zoom (the
/// middle, not a corner, so another window size shows the same place).
typedef BoardPlace = ({double x, double y, double scale});

/// Where a page was left, so switching tabs or going back keeps the place.
///
/// A scroll offset in logical pixels and the selection in a note's text; a canvas keeps its [board]
/// place.
final class EditorViewState {
  const EditorViewState({this.scrollOffset = 0, this.selection, this.board});

  static const top = EditorViewState();

  final double scrollOffset;

  /// UTF-16 selection in the note text (null: none kept).
  final SourceRange? selection;

  /// A canvas's place (null: it opens at its top left, or whole where that is readable).
  final BoardPlace? board;

  EditorViewState copyWith({double? scrollOffset, BoardPlace? board}) => EditorViewState(
    scrollOffset: scrollOffset ?? this.scrollOffset,
    selection: selection,
    board: board ?? this.board,
  );

  Map<String, Object?> toJson() => {
    if (scrollOffset != 0) 'scroll': scrollOffset,
    if (selection case final s?) 'selection': [s.start, s.end],
    if (board case final b?) 'board': [b.x, b.y, b.scale],
  };

  static EditorViewState fromJson(Object? json) {
    if (json is! Map) return top;
    final scroll = json['scroll'];
    final selection = switch (json['selection']) {
      [final int start, final int end] when 0 <= start && start <= end => SourceRange(start, end),
      _ => null,
    };
    final board = switch (json['board']) {
      [final num x, final num y, final num scale]
          when x.isFinite && y.isFinite && scale.isFinite && scale > 0 =>
        (x: x.toDouble(), y: y.toDouble(), scale: scale.toDouble()),
      _ => null,
    };
    return EditorViewState(
      scrollOffset: scroll is num && scroll.isFinite && scroll > 0 ? scroll.toDouble() : 0,
      selection: selection,
      board: board,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EditorViewState &&
      other.scrollOffset == scrollOffset &&
      other.selection?.start == selection?.start &&
      other.selection?.end == selection?.end &&
      other.board == board;

  @override
  int get hashCode => Object.hash(scrollOffset, selection?.start, selection?.end, board);

  @override
  String toString() => 'EditorViewState($scrollOffset, $selection, $board)';
}
