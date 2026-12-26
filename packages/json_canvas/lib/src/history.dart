import 'model.dart';

/// Undo and redo: whole-document snapshots (documents are immutable, so a snapshot is a
/// reference and unchanged nodes are shared).
final class CanvasHistory {
  CanvasHistory({this.limit = 200});

  final int limit;
  final List<CanvasDoc> _undo = [], _redo = [];

  List<CanvasDoc> get undoStack => List.unmodifiable(_undo);

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Call with the document as it was before a change.
  void record(CanvasDoc before) {
    _undo.add(before);
    if (_undo.length > limit) _undo.removeRange(0, _undo.length - limit);
    _redo.clear();
  }

  /// The document to show, given the current one; null when there is nothing to undo.
  CanvasDoc? undo(CanvasDoc current) {
    if (_undo.isEmpty) return null;
    _redo.add(current);
    return _undo.removeLast();
  }

  CanvasDoc? redo(CanvasDoc current) {
    if (_redo.isEmpty) return null;
    _undo.add(current);
    return _redo.removeLast();
  }

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}
